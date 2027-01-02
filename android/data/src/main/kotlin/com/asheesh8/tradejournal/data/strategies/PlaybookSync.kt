package com.asheesh8.tradejournal.data.strategies

import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.SyncedPart
import com.asheesh8.tradejournal.data.sync.Trader
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.json
import java.time.Instant
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Keeps the playbook and the website's own strategy tables the same. */
class PlaybookSync(private val playbook: Playbook) : SyncedPart {
    private var askedAt: Instant? = null

    private val isStale
        get() = askedAt?.let { Instant.now() > it.plusSeconds(STALE_AFTER_SECONDS) } ?: true

    /**
     * Runs after every write anywhere in the app, so it only asks the server when something here changed, or after a
     * while.
     */
    override suspend fun sync(trader: Trader) {
        repeat(MOST_ROUNDS) {
            if (!isStale && !hasChangesFor(trader.id)) return
            runRound(trader)
            askedAt = Instant.now()
        }
    }

    private fun hasChangesFor(user: String): Boolean {
        val agreed = playbook.book.agreed?.takeIf { it.user == user } ?: return true
        val rows = listRows(playbook.book)
        return Table.entries.any { rows[it].orEmpty() != agreed.rows[it].orEmpty() }
    }

    private suspend fun runRound(trader: Trader) {
        val before = playbook.book
        val round = Round(trader, before, before.agreed?.takeIf { it.user == trader.id } ?: AgreedRows(trader.id))
        round.run()
        playbook.keep { now -> round.applyTo(now) }
        // Not written down yet, so it is not agreed yet either.
        if (playbook.saveFailed) throw Server.Failure.Unreachable()
    }

    /**
     * Takes what this phone wrote out of the account. Shared things stay, the same as shared trades, and so does what
     * was written on the website.
     */
    override suspend fun erase(trader: Trader) {
        val ids = playbook.book.agreed?.madeHere.orEmpty().sorted()
        for (table in listOf(Table.Tests, Table.WriteUps, Table.Strategies)) {
            deleteRows(trader, table, ids, "&is_public=is.false")
        }
    }

    override fun forget(phoneToo: Boolean) {
        askedAt = null
        if (phoneToo) playbook.erase() else playbook.keep { it.copy(agreed = null) }
    }

    private companion object {
        const val STALE_AFTER_SECONDS = 120L
        const val MOST_ROUNDS = 5
    }
}

/** One look at both sides, from reading the website to what both end up with. */
private class Round(private val trader: Trader, private val before: Playbook.Book, private val agreed: AgreedRows) {
    private val mine = listRows(before)
    private val theirs = mutableMapOf<Table, Map<String, ServerRow>>()
    /** What each row should be. Null for one that should be gone. */
    private val settled = mutableMapOf<Table, Map<String, Cells?>>()
    private val madeHere = agreed.madeHere.toMutableSet()

    suspend fun run() {
        for (table in Table.entries) theirs[table] = readAll(trader, table)
        for (table in Table.entries) {
            settled[table] = settle(table)
            sendChanges(table)
            sendNew(table)
        }
        // Strategies go last, after what names them.
        for (table in Table.entries.reversed()) {
            val gone = settled.getValue(table).filter { (id, cells) -> cells == null && isOnWebsite(table, id) }.keys
            deleteRows(trader, table, gone.sorted())
            madeHere -= gone
        }
    }

    private fun isOnWebsite(table: Table, id: String) = id in theirs.getValue(table)

    private fun settle(table: Table): Map<String, Cells?> {
        val here = mine.getValue(table)
        val there = theirs.getValue(table)
        val base = agreed.rows[table].orEmpty()
        return (here.keys + there.keys + base.keys).associateWith { id ->
            val row = settleRow(base[id], here[id], there[id]?.cells)
            if (table == Table.Strategies) row else withoutLostStrategy(table, row)
        }
    }

    /** The website drops a strategy's write-ups with it, and unlinks its tests. */
    private fun withoutLostStrategy(table: Table, row: Cells?): Cells? {
        val strategy = row?.get("strategy_id")?.contentOrNull ?: return row
        if (settled.getValue(Table.Strategies)[strategy] != null) return row
        return if (table == Table.Tests) row + ("strategy_id" to JsonNull) else null
    }

    private suspend fun sendChanges(table: Table) {
        for ((id, cells) in settled.getValue(table)) {
            val old = theirs.getValue(table)[id]?.cells ?: continue
            val changes = cells?.filter { (column, cell) -> cell != old[column] }.orEmpty()
            if (changes.isEmpty()) continue
            val body = JsonObject(changes + ("updated_at" to JsonPrimitive(Instant.now().toString())))
            trader.ask("rest/v1/${table.path}?id=eq.$id&user_id=eq.${trader.id}", "PATCH", "$body", "return=minimal")
        }
    }

    private suspend fun sendNew(table: Table) {
        val new = settled.getValue(table).filter { (id, cells) -> cells != null && !isOnWebsite(table, id) }
        for (some in new.entries.chunked(500)) {
            addRows(table, some.map { (id, cells) -> fullRow(table, id, cells.orEmpty()) })
        }
        madeHere += new.keys
    }

    private fun fullRow(table: Table, id: String, cells: Cells): Cells {
        val own = id.uppercase()
        val strategy = before.strategies.firstOrNull { it.id == own }
        val extra: Cells =
            when (table) {
                Table.Strategies -> mapOf("source_strategy_id" to idCell(strategy?.copiedFrom))
                Table.Tests -> mapOf("trade_context" to JsonPrimitive("backtest"))
                Table.WriteUps -> emptyMap()
            }
        val at =
            when (table) {
                Table.Strategies -> strategy?.at
                Table.Tests -> before.tests.firstOrNull { it.id == own }?.at
                Table.WriteUps -> before.writeUps.firstOrNull { it.id == own }?.at
            }
        val created = JsonPrimitive((at ?: Clock.now).toString())
        return cells + extra + mapOf("id" to idCell(id), "user_id" to idCell(trader.id), "created_at" to created)
    }

    private suspend fun addRows(table: Table, rows: List<Cells>) {
        suspend fun send(rows: List<Cells>) =
            trader.ask("rest/v1/${table.path}", "POST", "${JsonArray(rows.map(::JsonObject))}", "return=minimal")
        try {
            send(rows)
        } catch (failure: Server.Failure.TurnedDown) {
            if (failure.status != 409 || table != Table.Strategies) throw failure
            // The strategy one was copied from has been deleted since.
            send(rows.map { it + ("source_strategy_id" to JsonNull) })
        }
    }

    /**
     * Something may have been written while the server was answering, so this settles once more against what is here
     * [now].
     */
    fun applyTo(now: Playbook.Book): Playbook.Book {
        val here = listRows(now)
        var next = now
        for ((table, rows) in settled) {
            for ((id, result) in rows) {
                val end = settleRow(mine.getValue(table)[id], here.getValue(table)[id], result)
                if (end != here.getValue(table)[id]) next = next.withRow(table, id, end, theirs.getValue(table)[id])
            }
        }
        val rows = settled.mapValues { (_, rows) -> rows.filterNotNullValues() }
        return next.copy(agreed = agreed.copy(rows = rows, madeHere = madeHere))
    }
}

private fun <K, V : Any> Map<K, V?>.filterNotNullValues(): Map<K, V> = buildMap {
    for ((key, value) in this@filterNotNullValues) if (value != null) put(key, value)
}

private const val PAGE = 1000

private suspend fun readAll(trader: Trader, table: Table): Map<String, ServerRow> {
    val extra = if (table == Table.Strategies) listOf("source_strategy_id") else emptyList()
    val columns = (listOf("id", "created_at") + table.columns + extra).joinToString(",")
    val query = "rest/v1/${table.path}?select=$columns&user_id=eq.${trader.id}${table.filter}&order=id&limit=$PAGE"
    val all = mutableMapOf<String, ServerRow>()
    while (true) {
        val rows = readRows(trader.ask("$query&offset=${all.size}"))
        rows.mapNotNull { readRow(table, it) }.associateByTo(all) { it.id }
        if (rows.size < PAGE) return all
    }
}

private fun readRows(text: String): List<JsonObject> =
    try {
        (json.parseToJsonElement(text) as JsonArray).map { it as JsonObject }
    } catch (_: IllegalArgumentException) {
        throw Server.Failure.Unreadable()
    } catch (_: ClassCastException) {
        throw Server.Failure.Unreadable()
    }

private suspend fun deleteRows(trader: Trader, table: Table, ids: List<String>, only: String = "") {
    for (some in ids.chunked(100)) {
        val which = "id=in.(${some.joinToString(",")})&user_id=eq.${trader.id}$only"
        trader.ask("rest/v1/${table.path}?$which", "DELETE", prefer = "return=minimal")
    }
}

/** A strategy another trader chose to share. */
data class SharedStrategy(val strategy: Strategy, val trader: String, val owner: String)

/** The newest shared ones, or the one with this [id]. */
suspend fun findSharedStrategies(trader: Trader, id: String? = null): List<SharedStrategy> =
    readShared(
        trader,
        if (id != null) "&id=eq.${id.lowercase()}" else "&user_id=neq.${trader.id}&order=created_at.desc&limit=50",
    )

/** What one trader chose to share, newest first. */
suspend fun findStrategiesSharedBy(trader: Trader, owner: String): List<SharedStrategy> =
    readShared(trader, "&user_id=eq.${owner.lowercase()}&order=created_at.desc&limit=50")

private suspend fun readShared(trader: Trader, which: String): List<SharedStrategy> {
    val columns = (listOf("id", "user_id", "created_at") + Table.Strategies.columns).joinToString(",")
    val reply = trader.ask("rest/v1/strategies?select=$columns,profiles(username)&is_public=is.true$which")
    return readRows(reply).mapNotNull { row ->
        val found = readRow(Table.Strategies, row) ?: return@mapNotNull null
        val strategy = Playbook.Book().withRow(Table.Strategies, found.id, found.cells, found).strategies.single()
        val username = ((row["profiles"] as? JsonObject)?.get("username") as? JsonPrimitive)?.contentOrNull
        val owner = (row["user_id"] as? JsonPrimitive)?.contentOrNull.orEmpty()
        SharedStrategy(strategy, username ?: "a trader", owner)
    }
}

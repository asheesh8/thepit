package com.asheesh8.tradejournal.data.strategies

import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.next
import java.time.Instant
import java.time.OffsetDateTime
import java.time.format.DateTimeParseException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull

/** One row of ThePit's database: a value for each column. */
typealias Cells = Map<String, JsonPrimitive>

/** What the phone and the website both write. Everything else in a row is left alone. */
@Serializable
enum class Table(
    val path: String,
    val columns: List<String>,
    /** Which of its rows are ours. */
    val filter: String = "",
) {
    // In this order: tests and write-ups name their strategy.
    Strategies("strategies", listOf("name", "is_public") + StrategyLine.entries.map { it.column }),
    Tests(
        "entries",
        listOf("strategy_id", "symbol", "direction", "pnl", "risk_amount", "reflection", "is_public"),
        "&trade_context=eq.backtest",
    ),
    WriteUps(
        "backtest_reflections",
        listOf(
            "strategy_id",
            "title",
            "body",
            "sample_size",
            "lesson",
            "next_follow_through",
            "completed_follow_through",
            "is_public",
        ),
    ),
}

/** What this phone and the account last agreed on. Ids are in the server's own form, in small letters. */
@Serializable
data class AgreedRows(
    val user: String,
    val rows: Map<Table, Map<String, Cells>> = emptyMap(),
    /** Written on this phone, so deleting everything takes them out of the account too. */
    val madeHere: Set<String> = emptySet(),
)

/** One row as the server sent it. */
internal class ServerRow(val id: String, val at: Instant?, val copiedFrom: String?, val cells: Cells)

/**
 * Settles one row between the phone's [mine] and the website's [theirs]. [base] is what they last agreed on. A column
 * changed on one side wins over one that wasn't. Changed on both, the phone's words stay. Something written beats
 * something deleted.
 */
fun settleRow(base: Cells?, mine: Cells?, theirs: Cells?): Cells? {
    if (mine == theirs) return mine
    if (base == null) {
        if (mine == null || theirs == null) return mine ?: theirs
        return theirs + mine.filterValues { it.contentOrNull?.isNotEmpty() == true }
    }
    if (mine == null) return theirs.takeIf { it != base }
    if (theirs == null) return mine.takeIf { it != base }
    return mine.mapValues { (column, here) -> if (here == base[column]) theirs[column] ?: here else here }
}

// Out of the book

internal fun listRows(book: Playbook.Book): Map<Table, Map<String, Cells>> =
    mapOf(
        Table.Strategies to book.strategies.associate { it.id.lowercase() to strategyCells(it) },
        Table.Tests to book.tests.associate { it.id.lowercase() to testCells(it) },
        Table.WriteUps to book.writeUps.associate { it.id.lowercase() to writeUpCells(it) },
    )

private fun strategyCells(strategy: Strategy): Cells = buildMap {
    put("name", JsonPrimitive(strategy.name))
    put("is_public", JsonPrimitive(strategy.shared))
    for (line in StrategyLine.entries) put(line.column, JsonPrimitive(strategy.words[line].orEmpty()))
}

private fun testCells(test: TestTrade): Cells =
    mapOf(
        "strategy_id" to idCell(test.strategy),
        "symbol" to JsonPrimitive(test.market),
        "direction" to JsonPrimitive(if (test.side == Side.Short) "short" else "long"),
        "pnl" to numberCell(test.result),
        "risk_amount" to numberCell(test.risk),
        "reflection" to JsonPrimitive(test.note),
        "is_public" to JsonPrimitive(test.shared),
    )

private fun writeUpCells(writeUp: WriteUp): Cells =
    mapOf(
        "strategy_id" to idCell(writeUp.strategy),
        "title" to JsonPrimitive(writeUp.title),
        "body" to JsonPrimitive(writeUp.body),
        "sample_size" to numberCell(writeUp.tests?.toDouble()),
        "lesson" to JsonPrimitive(writeUp.lesson),
        "next_follow_through" to JsonPrimitive(writeUp.next),
        "completed_follow_through" to JsonPrimitive(writeUp.done),
        "is_public" to JsonPrimitive(writeUp.shared),
    )

internal fun idCell(id: String?): JsonPrimitive = if (id == null) JsonNull else JsonPrimitive(id.lowercase())

/**
 * Always the same letters for the same number, because rows are compared. The server writes 100.00 where we write 100.
 */
private fun numberCell(number: Double?): JsonPrimitive =
    when {
        number == null -> JsonNull
        number % 1 == 0.0 -> JsonPrimitive(number.toLong())
        else -> JsonPrimitive(number)
    }

// Into the book

internal fun readRow(table: Table, row: JsonObject): ServerRow? {
    fun cell(column: String) = row[column] as? JsonPrimitive ?: JsonNull
    val id = cell("id").contentOrNull ?: return null
    val cells =
        table.columns.associateWith { column ->
            val cell = cell(column)
            if (cell.isString || cell.booleanOrNull != null) cell else numberCell(cell.doubleOrNull)
        }
    return ServerRow(id, readTime(cell("created_at").contentOrNull), readId(cell("source_strategy_id")), cells)
}

private fun readTime(text: String?): Instant? =
    try {
        text?.let { OffsetDateTime.parse(it).toInstant() }
    } catch (_: DateTimeParseException) {
        null
    }

/** In the phone's own form, which the iPhone app uses too. */
private fun readId(cell: JsonPrimitive?) = cell?.contentOrNull?.uppercase()

/** Puts a row into the book, in place of the one with the same [id]. Null takes it out. */
internal fun Playbook.Book.withRow(table: Table, id: String, cells: Cells?, sent: ServerRow?): Playbook.Book {
    val own = id.uppercase()
    val at = sent?.at ?: Clock.now
    if (cells == null) return without(table, own)
    return when (table) {
        Table.Strategies -> {
            val old = strategies.firstOrNull { it.id == own } ?: Strategy(own, copiedFrom = sent?.copiedFrom, at = at)
            copy(strategies = strategies.putting(old.reading(cells)) { it.id })
        }
        Table.Tests -> {
            val old = tests.firstOrNull { it.id == own } ?: TestTrade(own, at = at)
            copy(tests = tests.putting(old.reading(cells)) { it.id })
        }
        Table.WriteUps -> {
            val strategy = readId(cells["strategy_id"]) ?: return without(table, own)
            val old = writeUps.firstOrNull { it.id == own } ?: WriteUp(own, strategy, at = at)
            copy(writeUps = writeUps.putting(old.copy(strategy = strategy).reading(cells)) { it.id })
        }
    }
}

private fun Playbook.Book.without(table: Table, id: String) =
    when (table) {
        Table.Strategies -> copy(strategies = strategies.filter { it.id != id }, desks = desks - id)
        Table.Tests -> copy(tests = tests.filter { it.id != id })
        Table.WriteUps -> copy(writeUps = writeUps.filter { it.id != id })
    }

private fun Cells.text(column: String) = this[column]?.contentOrNull.orEmpty()

private fun Cells.isTrue(column: String) = this[column]?.booleanOrNull == true

private fun Strategy.reading(cells: Cells): Strategy {
    val written = StrategyLine.entries.associateWith { cells.text(it.column) }.filterValues { it.isNotEmpty() }
    return copy(name = cells.text("name"), words = written, shared = cells.isTrue("is_public"))
}

private fun TestTrade.reading(cells: Cells) =
    copy(
        strategy = readId(cells["strategy_id"]),
        market = cells.text("symbol"),
        side = if (cells.text("direction") == "short") Side.Short else Side.Long,
        result = cells["pnl"]?.doubleOrNull,
        risk = cells["risk_amount"]?.doubleOrNull,
        note = cells.text("reflection"),
        shared = cells.isTrue("is_public"),
    )

private fun WriteUp.reading(cells: Cells) =
    copy(
        title = cells.text("title"),
        body = cells.text("body"),
        tests = cells["sample_size"]?.doubleOrNull?.toInt(),
        lesson = cells.text("lesson"),
        next = cells.text("next_follow_through"),
        done = cells.isTrue("completed_follow_through"),
        shared = cells.isTrue("is_public"),
    )

package com.asheesh8.tradejournal.data.strategies

import com.asheesh8.tradejournal.data.journal.SavedFile
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.WriteUp
import java.io.File
import java.time.Instant
import kotlinx.serialization.Serializable

/** Strategies, tests and write-ups, kept in their own file on this phone. */
class Playbook(file: File?) {
    /** What the last run of tests was set to. */
    @Serializable
    data class Desk(
        val market: String,
        val side: Side = Side.Long,
        /** Dollars in 1R. */
        val risk: Int,
    )

    @Serializable
    data class Book(
        val strategies: List<Strategy> = emptyList(),
        val tests: List<TestTrade> = emptyList(),
        val writeUps: List<WriteUp> = emptyList(),
        val desks: Map<String, Desk> = emptyMap(),
        /** What this phone and the account last agreed on. */
        val agreed: AgreedRows? = null,
    )

    private val kept = SavedFile(file, Book.serializer()) { Book() }
    val book: Book
        get() = kept.value

    val saveFailed
        get() = kept.failed

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}

    /** Called only when the trader changed something, so it can be sent. */
    var written: () -> Unit = {}

    fun change(edit: (Book) -> Book) {
        val before = book
        keep(edit)
        if (book != before) written()
    }

    /** The same, for what doesn't have to be sent. */
    fun keep(edit: (Book) -> Book) {
        kept.set(edit(book))
        changed()
    }

    fun save() {
        kept.save()
        changed()
    }

    fun erase() {
        kept.erase()
        changed()
    }

    // Reading

    fun findStrategy(id: String?) = book.strategies.firstOrNull { it.id == id }

    /** Newest first. */
    fun listTests(strategy: String): List<TestTrade> {
        // Two taps can fall in the same millisecond. The one added last is still the newest.
        return book.tests.filter { it.strategy == strategy }.asReversed().sortedByDescending { it.at }
    }

    /** Newest first. */
    fun listWriteUps(strategy: String) =
        book.writeUps.filter { it.strategy == strategy }.asReversed().sortedByDescending { it.at }

    /** The tests made since the last write-up, or all of them. */
    fun listFreshTests(strategy: String): List<TestTrade> {
        val all = listTests(strategy)
        val last = listWriteUps(strategy).firstOrNull() ?: return all
        return all.filter { it.at > last.at }.ifEmpty { all }
    }

    /** The last one waited for comes first. */
    fun listByLastUse(signed: List<CheckIn>): List<Strategy> {
        val lastSigned = signed.mapNotNull { day -> day.own?.let { it.id to (day.signedAt ?: Instant.MIN) } }.toMap()
        return book.strategies.sortedByDescending { maxOf(lastSigned[it.id] ?: Instant.MIN, it.at) }
    }

    // Changing

    /** Writes it over the old one, or adds it. */
    fun put(strategy: Strategy) = change { book ->
        book.copy(strategies = book.strategies.putting(strategy) { it.id })
    }

    fun edit(id: String, edit: (Strategy) -> Strategy) {
        findStrategy(id)?.let { put(edit(it)) }
    }

    /** Its tests and write-ups go with it. Real trades stay in the journal. */
    fun removeStrategy(id: String) = change { book ->
        book.copy(
            strategies = book.strategies.filter { it.id != id },
            tests = book.tests.filter { it.strategy != id },
            writeUps = book.writeUps.filter { it.strategy != id },
            desks = book.desks - id,
        )
    }

    /** Someone's shared strategy, as this trader's own and private. */
    fun copyIntoMine(other: Strategy): Strategy {
        val names = generateSequence(2) { it + 1 }.map { "${other.name} $it" }
        val name = (sequenceOf(other.name) + names).first { name -> book.strategies.none { it.name == name } }
        val mine = Strategy(name = name, words = other.words, copiedFrom = other.id)
        put(mine)
        return mine
    }

    fun setDesk(strategy: String, desk: Desk) = keep { it.copy(desks = it.desks + (strategy to desk)) }

    /** One tap in a run of tests, counted in R. */
    fun logTest(strategy: String, multiple: Double) {
        val desk = book.desks[strategy] ?: return
        logTestInDollars(strategy, multiple * desk.risk)
    }

    fun logTestInDollars(strategy: String, dollars: Double) {
        val desk = book.desks[strategy] ?: return
        val risk = desk.risk.toDouble()
        val test = TestTrade(strategy = strategy, side = desk.side, market = desk.market, result = dollars, risk = risk)
        change { it.copy(tests = it.tests + test) }
    }

    fun writeTestNote(id: String, note: String) = change { book ->
        book.copy(tests = book.tests.map { if (it.id == id) it.copy(note = note.trim()) else it })
    }

    fun removeTest(id: String) = change { book -> book.copy(tests = book.tests.filter { it.id != id }) }

    fun put(writeUp: WriteUp) = change { book -> book.copy(writeUps = book.writeUps.putting(writeUp) { it.id }) }

    /** Ticks off what a write-up said to do next. */
    fun markWriteUp(id: String, isDone: Boolean) = editWriteUp(id) { it.copy(done = isDone) }

    fun shareWriteUp(id: String, isShared: Boolean) = editWriteUp(id) { it.copy(shared = isShared) }

    private fun editWriteUp(id: String, edit: (WriteUp) -> WriteUp) = change { book ->
        book.copy(writeUps = book.writeUps.map { if (it.id == id) edit(it) else it })
    }

    fun removeWriteUp(id: String) = change { book -> book.copy(writeUps = book.writeUps.filter { it.id != id }) }
}

/** In the place of the one with the same key, or at the end. */
internal fun <T> List<T>.putting(item: T, key: (T) -> String): List<T> {
    if (none { key(it) == key(item) }) return this + item
    return map { if (key(it) == key(item)) item else it }
}

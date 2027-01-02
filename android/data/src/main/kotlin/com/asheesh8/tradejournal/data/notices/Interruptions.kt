package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.journal.SavedFile
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.next
import java.io.File
import java.time.Instant
import java.time.LocalTime
import kotlinx.serialization.Serializable

/** What may interrupt the trader. Little by default, and every part has its own switch. */
@Serializable
data class InterruptionChoices(
    val calls: Boolean = true,
    val messages: Boolean = true,
    val groups: Boolean = false,
    /** Set by this phone for itself, so it works without an account. */
    val closeTheDay: Boolean = false,
)

/** Keeps the choices on this phone, and remembers which account knows them. */
class Interruptions(file: File?) {
    @Serializable
    internal data class Saved(
        val choices: InterruptionChoices = InterruptionChoices(),
        /** The server starts with the same defaults, so nothing is sent before a switch was touched. */
        val hasChosen: Boolean = false,
        /** The account that heard the latest choices. */
        val knownBy: String? = null,
    )

    private val kept = SavedFile(file, Saved.serializer()) { Saved() }

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}

    val choices: InterruptionChoices
        get() = kept.value.choices

    fun choose(choices: InterruptionChoices) {
        kept.set(Saved(choices, hasChosen = true))
        changed()
    }

    /** Tells the server, if [trader]'s account doesn't know yet. When that fails, the next call tries again. */
    suspend fun share(service: NoticesService, trader: String) {
        if (!kept.value.hasChosen || kept.value.knownBy == trader) return
        val sent = choices
        service.saveChoices(sent)
        // They may have changed on the way.
        if (sent == choices) kept.set(kept.value.copy(knownBy = trader))
    }

    fun erase() {
        kept.erase()
        changed()
    }
}

private val REMINDER_TIME = LocalTime.of(16, 15)
private const val REMINDER_COUNT = 5

/**
 * When to remind the trader to close the day: 4:15 in the afternoon in New York, when the stock market has closed, on
 * each of the next five weekdays. None for a day that is already closed.
 */
fun findReminderTimes(today: TradingDay, isTodayClosed: Boolean, now: Instant): List<Instant> =
    generateSequence(today) { it.next }
        .drop(if (isTodayClosed) 1 else 0)
        .map { it.at(REMINDER_TIME) }
        .filter { it > now }
        .take(REMINDER_COUNT)
        .toList()

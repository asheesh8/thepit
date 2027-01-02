package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.TradingDay
import java.io.File
import java.nio.file.Files
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlinx.coroutines.runBlocking

class InterruptionsTest {
    private val file = File(Files.createTempDirectory("interruptions").toFile(), "interruptions.json")

    /** Remembers what it was told, and can be out of reach. */
    private class Listener : NoticesService {
        val heard = mutableListOf<InterruptionChoices>()
        var isDown = false
        var whileSending: () -> Unit = {}

        override suspend fun loadNotices() = emptyList<Notice>()

        override suspend fun saveChoices(choices: InterruptionChoices) {
            if (isDown) throw Server.Failure.Unreachable()
            whileSending()
            heard += choices
        }
    }

    @Test
    fun theServerHearsEveryChangeOnce() = runBlocking {
        val server = Listener()
        val interruptions = Interruptions(file)
        interruptions.share(server, "ann")
        assertEquals(emptyList(), server.heard, "Nothing was chosen yet")

        val withGroups = InterruptionChoices(groups = true)
        interruptions.choose(withGroups)
        server.isDown = true
        assertFailsWith<Server.Failure.Unreachable> { interruptions.share(server, "ann") }

        // The app was closed in the meantime.
        val reopened = Interruptions(file)
        assertEquals(withGroups, reopened.choices)
        server.isDown = false
        repeat(2) { reopened.share(server, "ann") }
        assertEquals(listOf(withGroups), server.heard)
        reopened.share(server, "bo")
        assertEquals(2, server.heard.size, "Another account on this phone doesn't know them yet")
    }

    @Test
    fun aChangeOnTheWayIsSentNext() = runBlocking {
        val server = Listener()
        val interruptions = Interruptions(null)
        val noCalls = InterruptionChoices(calls = false)
        interruptions.choose(InterruptionChoices(messages = false))
        server.whileSending = { interruptions.choose(noCalls) }
        interruptions.share(server, "ann")
        server.whileSending = {}
        interruptions.share(server, "ann")
        assertEquals(noCalls, server.heard.last())
    }

    private fun reminders(now: String, isTodayClosed: Boolean = false): List<String> {
        val time = Instant.parse(now)
        return findReminderTimes(TradingDay.at(time), isTodayClosed, time).map { it.toString() }
    }

    @Test
    fun fiveWeekdaysAtAQuarterPastFour() {
        val expected =
            listOf(
                "2027-01-13T21:15:00Z",
                "2027-01-14T21:15:00Z",
                "2027-01-15T21:15:00Z",
                "2027-01-18T21:15:00Z",
                "2027-01-19T21:15:00Z",
            )
        assertEquals(expected, reminders("2027-01-13T15:00:00Z"))
    }

    @Test
    fun notForADayThatIsClosedOrOver() {
        assertEquals(
            "2027-01-14T21:15:00Z",
            reminders("2027-01-13T15:00:00Z", isTodayClosed = true).first(),
        )
        assertEquals("2027-01-14T21:15:00Z", reminders("2027-01-13T21:20:00Z").first())
        // Friday evening already belongs to Monday.
        assertEquals("2027-01-18T21:15:00Z", reminders("2027-01-15T23:30:00Z").first())
    }

    @Test
    fun itStaysAQuarterPastFourWhenTheClocksChange() {
        // New York moves its clocks on Sunday, March 14.
        val times = reminders("2027-03-12T15:00:00Z")
        assertEquals(listOf("2027-03-12T21:15:00Z", "2027-03-15T20:15:00Z"), times.take(2))
    }
}

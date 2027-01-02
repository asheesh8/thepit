package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlin.test.*

/** What the closed days say about the mornings. */
class PatternsTest {
    private val monday = Instant.parse("2027-01-04T15:00:00Z")
    private val today = TradingDay.at(monday)
    private val tomorrow = TradingDay.at(Instant.parse("2027-01-05T15:00:00Z"))

    private fun history(count: Int, short: Set<Int>, broke: Set<Int>): Pair<List<CheckIn>, List<Closing>> {
        val days = generateSequence(today) { it.previous }.take(count).toList()
        return days
            .mapIndexed { i, day ->
                CheckIn(day, sleep = if (i in short) Sleep.Under5 else Sleep.SevenPlus, signedAt = monday)
            }
            .reversed() to
            days
                .mapIndexed { i, day -> Closing(day, true, kept = if (i in broke) Limits.TooMany else Limits.Kept) }
                .reversed()
    }

    @Test
    fun patternsWaitForTenDaysAndCountBothSides() {
        val few = history(9, setOf(0, 1, 2, 3), setOf(0, 1, 2))
        assertTrue(Pattern.find(few.first, few.second).isEmpty())
        val enough = history(14, setOf(0, 1, 2, 3, 4), setOf(0, 1, 2, 9))
        val found = Pattern.find(enough.first, enough.second).single()
        assertEquals("sleep", found.id)
        assertEquals(listOf(3, 5, 1, 9), listOf(found.broke, found.days, found.otherBroke, found.otherDays))
    }

    @Test
    fun fourShortNightsSayWhatIsMissing() {
        val (checkIns, closings) = history(12, setOf(0, 1, 2, 3), setOf(0, 1, 2, 3))
        assertTrue(Pattern.find(checkIns, closings).isEmpty())
        assertEquals("1 more short night and I can compare sleep.", Pattern.missing(checkIns, closings))
    }

    @Test
    fun streakSkipsWeekends() {
        val (checkIns, closings) = history(7, emptySet(), setOf(0, 1, 2))
        assertEquals(7, Pattern.streak(checkIns, closings, today))
        assertEquals(7, Pattern.streak(checkIns, closings, tomorrow))
    }
}

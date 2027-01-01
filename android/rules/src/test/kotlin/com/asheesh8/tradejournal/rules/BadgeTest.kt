package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** What earns a badge. The same checks the iPhone app has. */
class BadgeTest {
    /** Trading days in a row, oldest first. */
    private fun tradingDays(count: Int): List<TradingDay> {
        val last = TradingDay.at(Instant.ofEpochSecond(1_767_000_000))
        return generateSequence(last) { it.previous }.take(count).toList().reversed()
    }

    private fun closing(day: TradingDay, kept: Limits = Limits.kept) =
        Closing(day, traded = true, kept = kept, signedAt = day.middle)

    private fun book(closings: List<Closing>, trades: List<Trade> = emptyList()) =
        Ledger.Book(closings = closings, trades = trades)

    private fun Ledger.Book.badge(kind: BadgeKind) = countBadges(this).first { it.kind == kind }

    @Test
    fun aNewTraderHasNoneYet() {
        val all = countBadges(Ledger.Book())
        assertEquals(11, all.size)
        assertTrue(all.all { !it.isEarned && it.count == 0 && it.progress == 0f })
    }

    @Test
    fun theNextOneIsTheClosest() {
        assertEquals(
            BadgeKind.Closed1,
            countBadges(Ledger.Book()).next?.kind,
            "Before any has begun, the easiest one",
        )
        val fourDays = book(tradingDays(4).map { closing(it) })
        assertEquals(BadgeKind.KeptLimits5InARow, countBadges(fourDays).next?.kind)
    }

    @Test
    fun onlyTheHighestOfEachIsShown() {
        val twentyDays = book(tradingDays(20).map { closing(it) })
        val shown = countBadges(twentyDays).highestEarned.map { it.kind }.toSet()
        val highest = setOf(BadgeKind.Closed20, BadgeKind.KeptLimits20InARow)
        assertEquals(highest, shown, "Not 1 day closed, and not 5 in a row")
    }

    @Test
    fun aBadDayStartsTheRunAgain() {
        val days = tradingDays(9)
        val book =
            book(
                days.mapIndexed { i, day ->
                    closing(day, if (i == 3) Limits.pastLoss else Limits.kept)
                }
            )
        assertEquals(days[8], book.badge(BadgeKind.KeptLimits5InARow).earnedOn)
        assertEquals(5, book.badge(BadgeKind.KeptLimits20InARow).count)
        assertEquals(
            8,
            book.badge(BadgeKind.KeptLimits50).count,
            "Not in a row, so the other eight all count",
        )
        assertEquals(days[0], book.badge(BadgeKind.Closed1).earnedOn)
    }

    @Test
    fun aBadDayLaterDoesNotTakeABadgeAway() {
        val days = tradingDays(9)
        val book =
            book(
                days.mapIndexed { i, day ->
                    closing(day, if (i == 6) Limits.sizedUp else Limits.kept)
                }
            )
        assertEquals(days[4], book.badge(BadgeKind.KeptLimits5InARow).earnedOn)
    }

    /** The log decides, not the answer. */
    @Test
    fun sayingTheLimitsWereKeptIsNotEnough() {
        val book = book(tradingDays(5).map { closing(it).copy(logged = Limits.pastLoss) })
        assertEquals(0, book.badge(BadgeKind.KeptLimits5InARow).count)
    }

    @Test
    fun walkingAwayTakesFifteenMinutes() {
        val days = tradingDays(4)
        fun trade(day: TradingDay, minute: Long, result: Int) =
            Trade(
                at = day.middle.plusSeconds(minute * 60),
                day = day,
                result = result,
                market = "MNQ",
            )
        val losses = days.flatMap { listOf(trade(it, 0, -50), trade(it, 5, -50)) }
        // Days 0 and 3 end after the second loss. Day 1 goes on after 15 minutes, and day 2 after
        // 14.
        val trades = losses + trade(days[1], 20, 80) + trade(days[2], 19, 80)
        val book = book(days.map { closing(it) }, trades)
        assertEquals(days[3], book.badge(BadgeKind.WalkedAway3).earnedOn)
        val without = book.copy(trades = trades.filter { it.day != days[3] })
        assertEquals(2, without.badge(BadgeKind.WalkedAway3).count)
    }

    @Test
    fun theOthersCountWhatTheyNameOnly() {
        val days = tradingDays(20)
        val closings = days.mapIndexed { i, day ->
            val closing =
                closing(day).copy(goal = if (i < 10) Goal.did else Goal.mostly, note = "wait")
            // Every fifth day without a trade. On the first of them the setup did come.
            val waited = if (i == 0) Waited.came else Waited.never
            if (i % 5 == 0) closing.copy(traded = false, kept = null, waited = waited) else closing
        }
        val trades = days.mapIndexed { i, day ->
            Trade(at = day.middle, day = day, result = 10, market = "MNQ", inPlan = i != 0)
        }
        val book = book(closings, trades)
        assertEquals(days[9], book.badge(BadgeKind.DidWhatISaid10).earnedOn)
        assertEquals(days[15], book.badge(BadgeKind.SatOut3).earnedOn)
        assertEquals(20, book.badge(BadgeKind.WroteNotes50).count)
        assertEquals(19, book.badge(BadgeKind.InPlan20InARow).count)
        assertEquals(days[19], book.badge(BadgeKind.Closed20).earnedOn)
    }
}

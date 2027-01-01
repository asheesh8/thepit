package com.asheesh8.tradejournal.rules

import java.time.Duration

/** What a badge counts. Badges with the same one are steps of the same climb. */
enum class Counted {
    LimitsInARow,
    Limits,
    ClosedDays,
    Walks,
    Waits,
    PlanInARow,
    Promises,
    Notes,
}

/** In the order they are shown: limits kept, then closed days, then what was done in the moment. */
enum class BadgeKind(
    val goal: Int,
    /** Follows the goal: "5 days in a row inside my limits". */
    val words: String,
    val counts: Counted,
) {
    KeptLimits5InARow(5, "days in a row inside my limits", Counted.LimitsInARow),
    KeptLimits20InARow(20, "days in a row inside my limits", Counted.LimitsInARow),
    KeptLimits50(50, "days inside my limits", Counted.Limits),
    Closed1(1, "day closed", Counted.ClosedDays),
    Closed20(20, "days closed", Counted.ClosedDays),
    Closed100(100, "days closed", Counted.ClosedDays),
    WalkedAway3(3, "walks after two losses", Counted.Walks),
    SatOut3(3, "days I waited and it never came", Counted.Waits),
    InPlan20InARow(20, "trades in a row in my plan", Counted.PlanInARow),
    DidWhatISaid10(10, "times I did what I told myself", Counted.Promises),
    WroteNotes50(50, "notes to the next day’s me", Counted.Notes);

    /** One miss starts the count again. */
    val isInARow
        get() = counts == Counted.LimitsInARow || counts == Counted.PlanInARow
}

/**
 * One of eleven badges for keeping one's word. None of them is for profit.
 *
 * They are worked out from the closed days and trades on this phone each time. Nothing is saved or
 * sent, so nobody else sees them, and a second phone with the same journal shows the same ones.
 */
data class Badge(
    val kind: BadgeKind,
    /** How far along it is now. Never more than the goal. */
    val count: Int,
    /** The day it was earned. A bad day later doesn't take it away. */
    val earnedOn: TradingDay? = null,
) {
    val isEarned
        get() = earnedOn != null

    /** From 0 to 1. */
    val progress
        get() = if (isEarned) 1f else count.toFloat() / kind.goal
}

/** All eleven, earned or not. */
fun countBadges(book: Ledger.Book): List<Badge> {
    val history = BadgeHistory(book)
    return BadgeKind.entries.map { kind -> countBadge(kind, history.steps(kind)) }
}

/**
 * The ones to show as earned, newest first. Of two that count the same thing, only the higher one,
 * because "20 days closed" already says "1 day closed".
 */
val List<Badge>.highestEarned: List<Badge>
    get() {
        val earned = filter { it.isEarned }
        val highest = earned.filter { badge ->
            earned.none { it.kind.counts == badge.kind.counts && it.kind.goal > badge.kind.goal }
        }
        return highest.sortedByDescending { it.earnedOn }
    }

/** The one that is closest. Before any has begun, the easiest one. */
val List<Badge>.next: Badge?
    get() = filter {
        !it.isEarned
    }
        .maxWithOrNull(compareBy<Badge> { it.progress }.thenByDescending { it.kind.goal })

/** Goes through the steps from the oldest, and stops on the day the goal is reached. */
private fun countBadge(kind: BadgeKind, steps: List<BadgeStep>): Badge {
    var count = 0
    for (step in steps) {
        if (step.counts) count += 1 else if (kind.isInARow) count = 0
        if (count == kind.goal) return Badge(kind, count, step.day)
    }
    return Badge(kind, count)
}

/** A day or a trade that either counts toward a badge or doesn't. */
private class BadgeStep(val day: TradingDay, val counts: Boolean)

private val LONG_ENOUGH_AWAY: Duration = Duration.ofMinutes(15)

/** The closed days and their trades, oldest first. */
private class BadgeHistory(book: Ledger.Book) {
    private val closings = book.closings.sortedBy { it.day }
    private val tradesByDay = book.trades.sortedBy { it.at }.groupBy { it.day }

    fun steps(kind: BadgeKind): List<BadgeStep> =
        when (kind.counts) {
            Counted.LimitsInARow,
            Counted.Limits -> days { it.keptLimits }
            Counted.ClosedDays -> days { true }
            Counted.Walks -> days { walkedAway(it.day) }
            Counted.Waits -> days { !it.traded && it.waited == Waited.never }
            Counted.PlanInARow -> trades { it.inPlan }
            Counted.Promises -> days { it.goal == Goal.did }
            Counted.Notes -> days { it.note.isNotEmpty() }
        }

    private fun days(counts: (Closing) -> Boolean) = closings.map { BadgeStep(it.day, counts(it)) }

    /** Only trades on closed days, because a day can still change until it is closed. */
    private fun trades(counts: (Trade) -> Boolean) = closings.flatMap { closing ->
        tradesOn(closing.day).map { BadgeStep(closing.day, counts(it)) }
    }

    private fun tradesOn(day: TradingDay) = tradesByDay[day].orEmpty()

    /**
     * After the first two losses in a row they stayed away for 15 minutes, or for the rest of the
     * day.
     */
    private fun walkedAway(day: TradingDay): Boolean {
        val trades = tradesOn(day)
        val secondLoss =
            (1..trades.lastIndex).firstOrNull { trades[it].lost && trades[it - 1].lost }
                ?: return false
        val next = trades.getOrNull(secondLoss + 1) ?: return true
        return Duration.between(trades[secondLoss].at, next.at) >= LONG_ENOUGH_AWAY
    }
}

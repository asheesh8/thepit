package com.asheesh8.tradejournal.review

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.log.TradesView
import com.asheesh8.tradejournal.navigation.JournalPart
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.playbook.StrategyList
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Pattern
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Segments
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.Words

/** What happened: every trade and every day, and the setups they come from. */
@Composable
fun JournalView() =
    when (LocalPit.current.part) {
        JournalPart.Trades -> TradesView()
        JournalPart.Days -> DaysView()
        JournalPart.Strategies -> StrategyList()
    }

@Composable
fun JournalParts() {
    val pit = LocalPit.current
    Segments(JournalPart.entries.map { it.title }, pit.part.ordinal) {
        pit.part = JournalPart.entries[it]
        pit.earlier = null
    }
}

// The week, and what the check-ins say

/** This week, or last week while this one is still empty. */
private fun Pit.latestWeek(): List<TradingDay> {
    val week = day.week
    val last = week[0].previous.week
    fun any(days: List<TradingDay>) = days.any { ledger.closing(it) != null || checkIn(it) != null }
    return if (!any(week) && any(last)) last else week
}

/** A finished week with no note yet. */
fun Pit.unfinishedWeek(): TradingDay? {
    val week = day.week
    val done = if (ledger.closing(week[4]) != null) week else week[0].previous.week
    return done[0].takeIf { first ->
        done.any { ledger.closing(it) != null } && ledger.book.weeks.none { it.week == first }
    }
}

/** One week in limits kept. Profit isn't on this page. */
@Composable
fun TheWeekView(of: TradingDay?) {
    val pit = LocalPit.current
    val book = pit.ledger.book
    val week = of?.week ?: pit.latestWeek()
    val closings = week.mapNotNull(pit.ledger::closing)
    val before = book.closings.any { it.day < week[0] }
    val unfinished = pit.unfinishedWeek() == week[0]
    val note = book.weeks.firstOrNull { it.week == week[0] }
    Screen(
        {
            Behind()
            Heading("${week[0].short} to ${week[4].short}")
        },
        {
            if (unfinished) {
                Button("Finish the week") { pit.page = Page.Week(week[0]) }
                Gap(4)
            }
        },
    ) {
        Ground {
            Block {
                Words(
                    if (closings.isEmpty()) listOf(app("I haven’t"), mine("closed a day"), app("this week."))
                    else
                        listOf(
                            app("I kept my limits on"),
                            mine("${closings.count { it.keptLimits }} of ${closings.size.of("day")}."),
                        ),
                    25,
                    Modifier.padding(start = 14.dp, end = 14.dp, top = 11.dp, bottom = 13.dp),
                )
                for (day in week) DayRow(pit, day)
            }
            if (note != null) Block { Told("One thing I’m changing", note.change, first = true) }
            val said =
                listOfNotNull(
                    habit(pit, week),
                    Pattern.streak(pit.store.signed, book.closings, pit.day)
                        .takeIf { it > 1 }
                        ?.let { listOf(app("I’ve opened and closed"), mine("$it days in a row.")) },
                ) +
                    Pattern.mistakes(book.trades).map { found ->
                        listOf(
                            app("When I ${found.tag.label}, I lost"),
                            mine("${found.lost} of ${found.all}."),
                            app("On my other trades,"),
                            mine("${found.otherLost} of ${found.otherAll}."),
                        )
                    }
            if (said.isNotEmpty())
                Block {
                    said.forEachIndexed { i, words ->
                        if (i > 0) Hair()
                        Words(words, 18, Modifier.padding(horizontal = 14.dp, vertical = 12.dp))
                    }
                }
            if (before)
                Block { Detail("The week before", first = true) { pit.page = Page.TheWeek(week[0].previous.week[0]) } }
        }
    }
}

@Composable
private fun DayRow(pit: Pit, day: TradingDay) {
    val closing = pit.ledger.closing(day)
    val morning = pit.checkIn(day)
    val text =
        when {
            closing != null -> if (closing.traded) closing.outcome?.label ?: "" else "didn’t need a trade"
            day > pit.day -> ""
            day == pit.day -> "still open"
            else -> if (morning == null) "nothing written" else "never closed it"
        }
    val broke = closing != null && !closing.keptLimits
    val open = if (closing != null || morning != null) ({ pit.open(Page.Day(day)) }) else null
    Detail(day.name, text, warns = broke, open = open)
}

/** What they said about the habit they chose, counted and not scored. */
private fun habit(pit: Pit, week: List<TradingDay>): List<Phrase>? {
    val answers = week.mapNotNull { pit.checkIn(it) }.filter { it.habitAnswer != null }
    val name = answers.lastOrNull()?.habit?.title?.lowercase() ?: return null
    val went = answers.count { it.habitAnswer == HabitAnswer.Done }
    val later = answers.count { it.habitAnswer == HabitAnswer.Later }
    return when {
        went + later == 0 -> null
        went == 0 -> listOf(app("I planned $name for after trading on"), mine("${later.of("day")}."))
        later == 0 -> listOf(app("I got $name in before trading on"), mine("${went.of("day")}."))
        else ->
            listOf(
                app("I got $name in before trading on"),
                mine("${went.of("day")},"),
                app("and planned it for after on"),
                mine("$later."),
            )
    }
}

@Composable
fun WhatTheySayView() {
    val pit = LocalPit.current
    val closings = pit.ledger.book.closings
    val days = Pattern.days(pit.store.signed, closings).size
    val found = Pattern.find(pit.store.signed, closings)
    Screen({
        Behind()
        Heading("What my check-ins say")
    }) {
        Ground {
            val inside = Modifier.padding(horizontal = 14.dp, vertical = 12.dp)
            if (days < Pattern.checkInsNeeded)
                Block {
                    Words(
                        listOf(
                            app("Not enough yet. I start comparing after"),
                            mine("${Pattern.checkInsNeeded} closed days."),
                            app("I have"),
                            mine("$days."),
                        ),
                        22,
                        inside,
                    )
                    Row(inside.fillMaxWidth().height(4.dp), Arrangement.spacedBy(4.dp)) {
                        for (i in 0 until Pattern.checkInsNeeded) Box(
                            Modifier.weight(1f)
                                .fillMaxHeight()
                                .background(if (i < days) LocalLook.current.ink else LocalLook.current.line)
                        )
                    }
                }
            else if (found.isEmpty())
                Block {
                    val missing = Pattern.missing(pit.store.signed, closings)
                    Words(
                        if (missing != null) listOf(app("Nothing stands out yet."), mine(missing))
                        else
                            listOf(
                                app(
                                    "Nothing stands out. Sleep, mood and arguments haven’t lined up with broken limits."
                                )
                            ),
                        22,
                        inside,
                    )
                }
            else {
                found.take(3).forEachIndexed { i, pattern ->
                    Block {
                        Words(
                            listOf(
                                app("${pattern.`when`} I broke my limits on"),
                                mine("${pattern.broke} of ${pattern.days.of("day")}."),
                            ),
                            if (i == 0) 34 else 22,
                            inside,
                        )
                        Hair()
                        Words(
                            listOf(app(pattern.otherwise), mine("${pattern.otherBroke} of ${pattern.otherDays}.")),
                            18,
                            inside,
                        )
                    }
                }
                Pattern.late(pit.ledger.book.trades)?.let {
                    Block {
                        Words(
                            listOf(
                                app("After 10:30 in New York I went off plan on"),
                                mine("${it.off} of ${it.all.of("trade")}."),
                                app("Before that,"),
                                mine("${it.earlyOff} of ${it.earlyAll}."),
                            ),
                            18,
                            inside,
                        )
                    }
                }
                Ink(LocalSurface.current.soft) {
                    Label(
                        "From $days closed days. They’re worked out on this phone.",
                        15,
                        Modifier.padding(horizontal = 2.dp),
                    )
                }
            }
        }
    }
}

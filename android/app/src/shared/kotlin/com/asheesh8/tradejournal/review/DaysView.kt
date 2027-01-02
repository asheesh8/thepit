package com.asheesh8.tradejournal.review

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.Upright
import com.asheesh8.tradejournal.shared.Words
import java.time.DayOfWeek
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

private fun monthOf(day: TradingDay): List<TradingDay> {
    val month = YearMonth.of(day.year, day.month)
    return (1..month.lengthOfMonth())
        .map { month.atDay(it) }
        .filter { it.dayOfWeek <= DayOfWeek.FRIDAY }
        .map(::TradingDay)
}

private val named = DateTimeFormatter.ofPattern("MMMM", Locale.US)
/** "January" */
val TradingDay.monthName: String
    get() = named.format(middle.atZone(newYork))

/** A month in limits kept. */
@Composable
fun DaysView() {
    val pit = LocalPit.current
    val at = pit.earlier ?: pit.day
    val month = monthOf(at)
    val open = pit.unclosed
    Screen(
        top = {
            TitleBar("Journal")
            JournalParts()
        },
        panel = { if (open != null) Go("Close ${open.name}", done = true) { pit.page = Page.Close(open) } },
    ) {
        Ground {
            Block {
                Words(
                    limitsKept(pit, month),
                    27,
                    Modifier.padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 16.dp),
                )
                Calendar(month)
            }
            Block {
                Detail("${at.monthName} in numbers", first = true) { pit.open(Page.MonthNumbers(at)) }
                if (pit.earlier == null) ThisWeek() else Detail("Back to ${pit.day.monthName}") { pit.earlier = null }
                val before = month.first().previous
                if (hasAnythingBy(pit, before)) Detail("The month before") { pit.earlier = before }
            }
        }
    }
}

private fun limitsKept(pit: Pit, month: List<TradingDay>): List<Phrase> {
    val closings = month.mapNotNull(pit.ledger::closing)
    val name = month.first().monthName
    if (closings.isEmpty())
        return listOf(
            app("I haven’t"),
            mine("closed a day"),
            app("in $name${if (pit.earlier == null) " yet" else ""}."),
        )
    val kept = closings.count { it.keptLimits }
    return listOf(app("I kept my limits on"), mine("$kept of ${closings.size.of("day")}"), app("in $name."))
}

private fun hasAnythingBy(pit: Pit, day: TradingDay) =
    pit.ledger.book.closings.any { it.day <= day } || pit.store.signed.any { it.day <= day }

@Composable
private fun ThisWeek() {
    val pit = LocalPit.current
    val unfinished = pit.unfinishedWeek()
    Detail("This week", if (unfinished != null) "Finish it" else "") { pit.open(Page.TheWeek(unfinished)) }
}

/** A month's trades added up, and what its check-ins have to do with it. */
@Composable
fun MonthNumbersView(at: TradingDay) {
    val pit = LocalPit.current
    val trades = pit.ledger.book.trades.filter { it.day.year == at.year && it.day.month == at.month }
    Screen({
        Behind()
        Heading("${at.monthName} in numbers")
    }) {
        Ground {
            Block {
                if (trades.isEmpty()) Said("I logged no trades in ${at.monthName}.")
                else {
                    Detail("Result", trades.net.signedDollars, first = true, open = null)
                    Detail("Made money", "${trades.count { it.result > 0 }} of ${trades.size}", open = null)
                    Detail("In the plan", "${trades.count { it.inPlan }} of ${trades.size}", open = null)
                }
            }
            Block { Detail("What my check-ins say", first = true) { pit.open(Page.WhatTheySay) } }
        }
    }
}

/**
 * Monday to Friday. A kept day has a solid square, a broken one a red outline and a word, and a day without a trade a
 * dash.
 */
@Composable
private fun Calendar(month: List<TradingDay>) {
    val look = LocalLook.current
    val cells: List<TradingDay?> = List(month.first().weekday - 2) { null } + month
    Hair()
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).clearAndSetSemantics {}) {
        listOf("Mon", "Tue", "Wed", "Thu", "Fri").forEachIndexed { i, name ->
            if (i > 0) Upright()
            Ink(look.soft) {
                Box(Modifier.weight(1f).heightIn(min = 30.dp).padding(start = 8.dp), Alignment.CenterStart) {
                    Short(name, 13)
                }
            }
        }
    }
    for (week in cells.chunked(5)) {
        Hair()
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            for (i in 0..4) {
                if (i > 0) Upright()
                Box(Modifier.weight(1f).heightIn(min = 57.dp)) { week.getOrNull(i)?.let { DayCell(it) } }
            }
        }
    }
}

@Composable
private fun DayCell(day: TradingDay) {
    val pit = LocalPit.current
    val look = LocalLook.current
    val closing = pit.ledger.closing(day)
    val brokeLimits = closing != null && !closing.keptLimits
    val isToday = day == pit.day
    val hasSomething = closing != null || pit.checkIn(day) != null || pit.ledger.trades(day).isNotEmpty()
    val isStrong = hasSomething || isToday
    val face: @Composable BoxScope.() -> Unit = {
        Box(
            Modifier.fillMaxWidth()
                .heightIn(min = 57.dp)
                .then(if (isToday) Modifier.border(2.dp, look.ink) else Modifier)
        ) {
            Column(Modifier.padding(start = 8.dp, top = 6.dp, bottom = 5.dp, end = 2.dp)) {
                Ink(if (isStrong) look.ink else look.soft) {
                    Short("${day.day}", 17, weight = if (isStrong) Bold else Regular)
                }
                if (brokeLimits) Ink(look.mark) { Short("Broke", 13) }
            }
            if (closing != null) DayMark(closing, Modifier.align(Alignment.TopEnd).padding(top = 9.dp, end = 8.dp))
        }
    }
    val says =
        listOf("${day.name}, ${day.short}", howItWent(day, closing, hasSomething, pit.day))
            .filter { it.isNotEmpty() }
            .joinToString(", ")
    if (hasSomething)
        Tap(
            { pit.open(Page.Day(day)) },
            Modifier.fillMaxWidth(),
            says = says,
            align = Alignment.TopStart,
            content = face,
        )
    else Box(Modifier.semantics(mergeDescendants = true) { contentDescription = says }, content = face)
}

/** The drawn mark says it to the eye, and this says it out loud. */
private fun howItWent(day: TradingDay, closing: Closing?, hasSomething: Boolean, today: TradingDay) =
    when {
        closing != null -> if (!closing.traded) "No trade" else if (closing.keptLimits) "Kept" else "Broke"
        day == today -> "Open"
        Session.NewYork.hours(day) == null -> "Closed"
        hasSomething -> "Not done"
        else -> ""
    }

/** A solid square for a kept day, a red outline for a broken one, a dash for a day without a trade. */
@Composable
private fun DayMark(closing: Closing, modifier: Modifier) {
    val look = LocalLook.current
    Canvas(modifier.size(12.dp)) {
        val line = 2.dp.toPx()
        when {
            !closing.keptLimits ->
                drawRect(
                    look.mark,
                    Offset(line / 2, line / 2),
                    Size(size.width - line, size.height - line),
                    style = Stroke(line),
                )
            !closing.traded -> drawRect(look.ink, Offset(0f, 4.5.dp.toPx()), Size(size.width, 3.dp.toPx()))
            else -> drawRect(look.ink)
        }
    }
}

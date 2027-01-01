package com.asheesh8.tradejournal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Journal
import com.asheesh8.tradejournal.rules.Kept
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Pattern
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Website
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.session
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.rules.waitingFor
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

/** What happened: every trade, and every day. */
@Composable
fun JournalView() {
    val pit = LocalPit.current
    if (pit.days) return DaysView()
    val book = pit.ledger.book
    /** Which filter is being chosen. */
    var choosing by rememberSaveable { mutableStateOf<String?>(null) }
    val sift = pit.sift
    LocalPlatform.current.Back(choosing != null || sift.isOn) { if (choosing != null) choosing = null else pit.sift = Sift() }
    Screen({
        TitleBar("Journal")
        Parts()
        if (book.trades.isNotEmpty()) {
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).page().padding(bottom = 10.dp), Arrangement.spacedBy(6.dp)) {
                Chip("Plan", sift.plan?.let { if (it) "In my plan" else "Not in my plan" }) { choosing = "plan" }
                Chip("Session", sift.session?.title) { choosing = "session" }
                if (book.accounts.size > 1) Chip("Account", pit.ledger.account(sift.account)?.name) { choosing = "account" }
            }
        }
    }, {
        fun set(new: Sift) { pit.sift = new; choosing = null }
        when (choosing) {
            "plan" -> Options("In my plan" to { set(sift.copy(plan = true)) }, "Not in my plan" to { set(sift.copy(plan = false)) }, "Both" to { set(sift.copy(plan = null)) }, close = { choosing = null })
            "session" -> Options(*Session.entries.map { it.title to { set(sift.copy(session = it)) } }.toTypedArray(), "Any time" to { set(sift.copy(session = null)) }, close = { choosing = null })
            "account" -> Many(330) { Options(*book.accounts.map { it.name to { set(sift.copy(account = it.id)) } }.toTypedArray(), "All of them" to { set(sift.copy(account = null)) }, close = { choosing = null }) }
            else -> Go("Log a trade") { pit.page = Page.Logging(null) }
        }
    }) { Trades() }
}

@Composable
private fun Parts() { val pit = LocalPit.current; Segments(listOf("Trades", "Days"), if (pit.days) 1 else 0) { pit.days = it == 1; pit.earlier = null } }

/** One filter. It is filled while it is on, and says what it is set to. */
@Composable
private fun Chip(name: String, value: String?, open: () -> Unit) {
    val look = LocalLook.current
    Tap(open, says = if (value == null) "Show by ${name.lowercase()}" else "$name, $value", tag = "filter $name", chosen = value != null, align = Alignment.Center) {
        Ink(if (value == null) look.ink else look.buttonInk) {
            Row(Modifier.heightIn(min = 34.dp).background(if (value == null) look.card else look.button).border(1.dp, if (value == null) look.line else look.button).padding(horizontal = 9.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { Short(value ?: name, 15, weight = Bold); Down() }
        }
    }
}

/** Newest first, a block for each day. */
@Composable
private fun Trades() {
    val pit = LocalPit.current
    val all = pit.ledger.book.trades
    val sift = pit.sift
    val shown = if (sift.isOn) all.filter(sift::takes) else all
    val here = shown.groupBy { it.day }
    // Trades written on the website sit under the ones logged here on the same day. They don't know their plan, session or account.
    val there = if (sift.isOn) emptyMap() else pit.sync.website.trades(besides = all).groupBy { it.day }
    val days = (here.keys + there.keys).sortedDescending()
    if (days.isEmpty() && !sift.isOn) return Ground {
        Block {
            Columns()
            Hair()
            Ink(LocalSurface.current.soft) { TradeLine("−$50", "Short MNQ", "Yes", false, null) }
            Hair()
            Words(listOf(mine("Nothing logged yet."), app("Each trade gets a row like this one. It takes about ten seconds.")), 18, Modifier.padding(14.dp))
        }
    }
    LazyColumn(Modifier.fillMaxSize().background(LocalLook.current.ground), contentPadding = PaddingValues(top = 12.dp, bottom = 20.dp, start = blockEdge, end = blockEdge), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        if (sift.isOn) item {
            val most = shown.mapNotNull { it.tag }.groupingBy { it }.eachCount().maxByOrNull { it.value }?.key
            Block(Modifier.padding(bottom = 6.dp)) {
                Facts(*listOfNotNull(Fact("Trades", "${shown.size} of ${all.size}"), Fact("Result", shown.net.signedDollars), most?.let { Fact("Mostly", it.reason, 1.3f) }).toTypedArray(), line = false)
                Hair()
                Tap({ pit.sift = Sift() }, Modifier.fillMaxWidth(), align = Alignment.Center) { Short("Show every trade", 16, weight = Bold) }
            }
        }
        days.forEachIndexed { i, day ->
            val trades = here[day].orEmpty(); val website = there[day].orEmpty()
            item(key = "day ${day.key}") { DayName(day, if (sift.isOn) emptyList() else trades) }
            item(key = "trades ${day.key}") {
                Block(Modifier.padding(bottom = 6.dp)) {
                    if (i == 0) Columns()
                    // A filter changes how many rows there are, so each goes by its own name.
                    trades.reversed().forEachIndexed { at, trade -> key(trade.id) { if (at > 0 || i == 0) Hair(); TradeRow(trade) } }
                    website.forEachIndexed { at, trade -> key(trade.id) { if (at > 0 || trades.isNotEmpty() || i == 0) Hair(); WebsiteRow(trade) } }
                }
            }
        }
    }
}

/** A day's name, its trades as small steps against its stop, and how it ended. */
@Composable
private fun DayName(day: TradingDay, trades: List<Trade>) {
    val pit = LocalPit.current
    val closing = pit.ledger.closing(day)
    val end = when {
        pit.sift.isOn -> ""
        closing != null -> if (!closing.traded) "Didn’t need a trade" else if (closing.keptLimits) "Kept my limits" else "Broke my limits"
        day == pit.day -> "Still open"
        trades.isEmpty() -> "From the website"
        else -> "Never closed"
    }
    if (stacked) return Ink(LocalSurface.current.soft) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 2.dp).semantics(mergeDescendants = true) { heading() }) {
            Short(if (day == pit.day) "Today, ${day.name}" else "${day.name}, ${day.short}", 15, weight = Bold)
            if (end.isNotEmpty()) Short(end, 15, weight = Bold)
        }
    }
    Row(Modifier.fillMaxWidth().padding(horizontal = 2.dp).semantics(mergeDescendants = true) { heading() }, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Ink(LocalSurface.current.soft) {
            Box(Modifier.weight(1f)) { Short(if (day == pit.day) "Today, ${day.name}" else "${day.name}, ${day.short}", 15, weight = Bold) }
            if (trades.isNotEmpty()) DaySteps(trades, pit.checkIn(day)?.stop?.loss, large = false, Modifier.width(84.dp))
            if (end.isNotEmpty()) Box(Modifier.widthIn(min = 112.dp), Alignment.CenterEnd) { Short(end, 15, weight = Bold) }
        }
    }
}

@Composable
private fun Columns() { if (!stacked) Ink(LocalSurface.current.soft) { Spread(28.dp, { Short("Result", 13) }, { Short("Trade", 13) }, { Short("In the plan?", 13) }, null) } }

/** The same four columns for every trade. */
@Composable
private fun Spread(tall: Dp, one: @Composable () -> Unit, two: @Composable () -> Unit, three: @Composable () -> Unit, end: (@Composable () -> Unit)?) =
    Row(Modifier.fillMaxWidth().heightIn(min = tall).padding(start = 14.dp, end = 12.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Box(Modifier.weight(0.86f)) { one() }
        Box(Modifier.weight(1.04f)) { two() }
        Box(Modifier.weight(1.3f)) { three() }
        Box(Modifier.width(12.dp)) { end?.invoke() }
    }

@Composable
fun TradeRow(trade: Trade) {
    val pit = LocalPit.current
    TradeLine(trade.result.signedDollars, "${trade.side.name.replaceFirstChar(Char::uppercase)} ${trade.market}", if (trade.inPlan) "Yes" else trade.tag?.let { "No, ${it.reason}" } ?: "No", !trade.inPlan, trade.sentence.spoken) { pit.open(Page.OneTrade(trade.id)) }
}

@Composable
fun WebsiteRow(entry: Website.Entry) { val pit = LocalPit.current; TradeLine(entry.amount, entry.what.unended, "On the website", false, "${entry.amount}. ${entry.what} From the website.", thin = true) { pit.open(Page.WebsiteTrade(entry.id)) } }

/** With large text there are no names over the columns, so the answer has to say what it answers. */
private fun planned(plan: String) = if (plan == "Yes") "In my plan" else if (plan.startsWith("No")) "Not in my plan" + plan.drop(2) else plan

@Composable
private fun TradeLine(result: String, what: String, plan: String, off: Boolean, says: String?, thin: Boolean = false, open: (() -> Unit)? = null) {
    val face: @Composable BoxScope.() -> Unit = {
        val heavy = if (open == null || thin) Medium else Bold
        val how: @Composable () -> Unit = { Ink(if (off) LocalSurface.current.mark else if (thin) LocalSurface.current.soft else LocalInk.current) { OneLine(if (stacked) planned(plan) else plan, 18.sp, weight = Medium, tracking = 0f, smallest = 0.7f) } }
        if (stacked) Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) { OneLine(result, 24.sp, weight = heavy); Short(what, 18); how() }
            if (open != null) Chevron()
        } else Spread(50.dp, { OneLine(result, 20.sp, weight = heavy, tracking = -0.02f) }, { Short(what, 18) }, how) { if (open != null) Chevron() }
    }
    val wide = Modifier.fillMaxWidth().marked(off)
    if (open != null) Tap(open, wide, says = says, content = face) else Box(wide.semantics(mergeDescendants = true) {}, content = face)
}

// Days

private fun monthOf(day: TradingDay): List<TradingDay> = YearMonth.of(day.year, day.month).let { month -> (1..month.lengthOfMonth()).map { month.atDay(it) }.filter { it.dayOfWeek.value <= 5 }.map(::TradingDay) }
private val named = DateTimeFormatter.ofPattern("MMMM", Locale.US)
private val TradingDay.monthName get() = named.format(middle.atZone(newYork))

/** A month in limits kept. */
@Composable
private fun DaysView() {
    val pit = LocalPit.current
    val at = pit.earlier ?: pit.day
    val month = monthOf(at)
    val closings = month.mapNotNull(pit.ledger::closing)
    val trades = pit.ledger.book.trades.filter { it.day.year == at.year && it.day.month == at.month }
    val before = month.first().previous.takeIf { last -> pit.ledger.book.closings.any { it.day <= last } || pit.store.signed.any { it.day <= last } }
    val open = pit.unclosed
    Screen({ TitleBar("Journal"); Parts() }, { if (open != null) Go("Close ${open.name}", done = true) { pit.page = Page.Close(open) } }) {
        Ground {
            Block {
                Words(
                    if (closings.isEmpty()) listOf(app("I haven’t"), mine("closed a day"), app("in ${at.monthName}${if (pit.earlier == null) " yet" else ""}."))
                    else listOf(app("I kept my limits on"), mine("${closings.count { it.keptLimits }} of ${closings.size.of("day")}"), app("in ${at.monthName}.")), 25, Modifier.padding(start = 14.dp, end = 14.dp, top = 11.dp, bottom = 13.dp),
                )
                Calendar(month)
            }
            if (trades.isNotEmpty()) Block { Facts(Fact("Result", trades.net.signedDollars), Fact("Won", "${trades.count { it.result > 0 }} of ${trades.size}"), Fact("In the plan", "${trades.count { it.inPlan }} of ${trades.size}"), line = false) }
            Block {
                val week = pit.latestWeek().mapNotNull(pit.ledger::closing)
                val unfinished = pit.unfinishedWeek()
                Detail("This week", if (unfinished != null) "Finish it" else if (week.isEmpty()) "no day closed yet" else "${week.count { it.keptLimits }} of ${week.size.of("day")} kept", first = true) { pit.open(Page.TheWeek(unfinished)) }
                val days = Pattern.days(pit.store.signed, pit.ledger.book.closings).size
                Detail("What my check-ins say", if (days < Pattern.checkInsNeeded) "after ${Pattern.checkInsNeeded} days" else "from $days days") { pit.open(Page.WhatTheySay) }
            }
            if (before != null || pit.earlier != null) Block {
                if (before != null) Detail(before.monthName, "the month before", first = true) { pit.earlier = before }
                if (pit.earlier != null) Detail("Back to ${pit.day.monthName}", first = before == null) { pit.earlier = null }
            }
        }
    }
}

/** Monday to Friday. A kept day has a solid square, a broken one a red outline and the red bar, and a day without a trade a dash. */
@Composable
private fun Calendar(month: List<TradingDay>) {
    val look = LocalLook.current
    val cells: List<TradingDay?> = List(month.first().weekday - 2) { null } + month
    Hair()
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).clearAndSetSemantics {}) {
        listOf("Mon", "Tue", "Wed", "Thu", "Fri").forEachIndexed { i, name -> if (i > 0) Upright(); Ink(look.soft) { Box(Modifier.weight(1f).heightIn(min = 30.dp).padding(start = 8.dp), Alignment.CenterStart) { Short(name, 13) } } }
    }
    for (week in cells.chunked(5)) {
        Hair()
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) { for (i in 0..4) { if (i > 0) Upright(); Box(Modifier.weight(1f).heightIn(min = 57.dp)) { week.getOrNull(i)?.let { DayCell(it) } } } }
    }
}

@Composable
private fun DayCell(day: TradingDay) {
    val pit = LocalPit.current
    val look = LocalLook.current
    val closing = pit.ledger.closing(day)
    val signed = pit.checkIn(day) != null
    val broke = closing != null && !closing.keptLimits
    val now = day == pit.day
    val something = closing != null || signed || pit.ledger.trades(day).isNotEmpty()
    val word = when {
        closing != null -> if (!closing.traded) "No trade" else if (broke) "Broke" else "Kept"
        now -> "Open"
        Session.newYork.hours(day) == null -> "Closed"
        something && day < pit.day -> "Not done"
        else -> ""
    }
    val face: @Composable BoxScope.() -> Unit = {
        Box(Modifier.fillMaxWidth().heightIn(min = 57.dp).then(if (now) Modifier.border(2.dp, look.ink) else Modifier)) {
            Column(Modifier.padding(start = 8.dp, top = 6.dp, bottom = 5.dp, end = 2.dp)) {
                Ink(if (something || now) look.ink else look.soft) { Short("${day.day}", 17, weight = if (something || now) Bold else Regular) }
                Ink(if (broke) look.mark else look.soft) { Short(word, 13) }
            }
            if (closing != null) Canvas(Modifier.align(Alignment.TopEnd).padding(top = 9.dp, end = 8.dp).size(12.dp)) {
                if (broke) drawRect(look.mark, Offset(1.dp.toPx(), 1.dp.toPx()), Size(size.width - 2.dp.toPx(), size.height - 2.dp.toPx()), style = Stroke(2.dp.toPx()))
                else if (!closing.traded) drawRect(look.ink, Offset(0f, 4.5.dp.toPx()), Size(size.width, 3.dp.toPx()))
                else drawRect(look.ink)
            }
        }
    }
    if (something) Tap({ pit.open(Page.Day(day)) }, Modifier.fillMaxWidth().marked(broke), says = "${day.name}, ${day.short}, $word", align = Alignment.TopStart, content = face)
    else Box(Modifier.semantics(mergeDescendants = true) { contentDescription = listOf("${day.name}, ${day.short}", word).filter { it.isNotEmpty() }.joinToString(", ") }, content = face)
}

// One day

private class Held(val name: String, val said: String, val did: String, val broke: Boolean)

/** What was said that morning against what was done. */
private fun Pit.held(day: TradingDay): List<Held> {
    val morning = checkIn(day) ?: return emptyList()
    val trades = ledger.trades(day)
    val closing = ledger.closing(day)
    val waiting = morning.waitingFor ?: return listOf(Held("Waiting for", "no trade today", if (trades.isEmpty()) "Didn’t trade" else "Traded ${trades.size.times}", trades.isNotEmpty()))
    return buildList {
        morning.stop?.let { stop ->
            add(Held("Most trades", "${stop.trades}", if (trades.isEmpty()) "Took none" else "Took ${trades.size}", trades.size > stop.trades))
            val low = -trades.low
            add(Held("Most I’d lose", stop.loss.dollars, if (low == 0) "Lost nothing" else if (trades.net == trades.low) "Lost ${low.dollars}" else "Was down ${low.dollars}", Closing.broken(trades, stop) == Limits.pastLoss))
        }
        val off = trades.count { !it.inPlan }
        add(Held("Waiting for", waiting, when {
            trades.isEmpty() -> closing?.waited?.let { "It ${it.label}" } ?: "Didn’t trade"
            off == 0 -> if (trades.size == 1) "It was in the plan" else "All ${trades.size} were in the plan"
            else -> "${trades.size - off} of ${trades.size} ${if (trades.size - off == 1) "was" else "were"} in the plan"
        }, off > 0))
        val promise = morning.promise ?: return@buildList
        val twice = trades.zipWithNext().any { (a, b) -> a.lost && b.lost }
        val minutes = ledger.minutesAway(day)
        add(Held("After two losses", promise.words, when {
            !twice -> "Didn’t lose two in a row"
            minutes == null -> "Didn’t trade again"
            promise == Promise.stopForDay -> "Kept trading"
            else -> "Traded again ${maxOf(1, minutes).of("minute")} later"
        }, twice && minutes != null && (promise == Promise.stopForDay || promise == Promise.walkAway && minutes < 15)))
    }
}

/** One day: its trades as steps, what was said beside what was done, and how it was closed. */
@Composable
fun DayView(day: TradingDay) {
    val pit = LocalPit.current
    val look = LocalLook.current
    val trades = pit.ledger.trades(day)
    val closing = pit.ledger.closing(day)
    val morning = pit.checkIn(day)
    Screen({ Behind(); Heading(day.name, day.long) }, { if (closing == null && day == pit.unclosed) { Button("Close ${day.name}") { pit.page = Page.Close(day) }; Gap(4) } }) {
        Ground {
            if (trades.isNotEmpty()) Block { DaySteps(trades, morning?.stop?.loss, large = true, Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) }
            val held = pit.held(day)
            if (held.isEmpty()) Block { Said("I didn’t check in, so there’s nothing to hold this day to.") }
            else Block {
                if (!stacked) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                    Label("What I said", 17, Modifier.weight(1f).padding(horizontal = 14.dp, vertical = 10.dp), Bold); Upright(); Label("What I did", 17, Modifier.weight(1f).padding(horizontal = 14.dp, vertical = 10.dp), Bold)
                }
                held.forEachIndexed { i, row ->
                    if (i > 0 || !stacked) Hair()
                    @Composable fun said(modifier: Modifier) = Column(modifier.padding(start = 14.dp, end = 10.dp, top = 8.dp, bottom = 10.dp)) { Ink(look.soft) { Label(row.name, 13) }; Typed(row.said, 18) }
                    @Composable fun did(modifier: Modifier) = Column(modifier.padding(start = 14.dp, end = 10.dp, top = 8.dp, bottom = 10.dp)) { if (!stacked) Label(" ", 13); Ink(if (row.broke) look.mark else look.ink) { Typed(row.did, 18, weight = Bold) } }
                    if (stacked) Column(Modifier.fillMaxWidth().marked(row.broke).semantics(mergeDescendants = true) {}) { said(Modifier); did(Modifier) }
                    else Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).marked(row.broke).semantics(mergeDescendants = true) {}) { said(Modifier.weight(1f)); Upright(); did(Modifier.weight(1f)) }
                }
            }
            if (trades.isNotEmpty()) { Group(trades.size.of("trade"), trades.net.signedDollars); Block { trades.forEachIndexed { i, trade -> if (i > 0) Hair(); TradeRow(trade) } } }
            if (closing != null || morning != null) Block {
                var first = true
                @Composable fun told(name: String, words: String) { Told(name, words, first = first); first = false }
                if (closing != null) {
                    closing.kept?.let { told("At the close I said I", it.label) }
                    closing.hit?.let { told("It hit me", it.label) }
                    val goal = closing.goal
                    closing.goalNote?.let { told("I’d told myself", "${it.ended}${if (goal == null) "" else " I ${goal.label}."}") }
                    if (closing.note.isNotEmpty()) told("I told myself next time", closing.note)
                }
                morning?.signedAt?.let { at -> Detail("The check-in I signed", LocalPlatform.current.time(at), first = first) { pit.open(Page.Signed(day)) } }
            }
        }
    }
}

/** Every answer of a signed check-in. */
@Composable
fun SignedView(day: TradingDay) {
    val pit = LocalPit.current
    val checkIn = pit.checkIn(day)
    Screen({ Behind(); Heading("My plan for ${day.name}") }) {
        Ground {
            val at = checkIn?.signedAt ?: return@Ground
            val rows = checkIn.answers
            Slip("${day.name}, ${day.long}", LocalPlatform.current.time(at), rows, rows.size, pit.store.signed.indexOfFirst { it.day == day } + 1)
            Ink(LocalSurface.current.soft) { Label("Each bar is one answer. Only I can see how I slept and felt.", 16, Modifier.padding(horizontal = 2.dp)) }
        }
    }
}

// The week, and what the check-ins say

/** This week, or last week while this one is still empty. */
fun Pit.latestWeek(): List<TradingDay> {
    val week = day.week
    val last = week[0].previous.week
    fun any(days: List<TradingDay>) = days.any { ledger.closing(it) != null || checkIn(it) != null }
    return if (!any(week) && any(last)) last else week
}

/** A finished week with no note yet. */
fun Pit.unfinishedWeek(): TradingDay? {
    val week = day.week
    val done = if (ledger.closing(week[4]) != null) week else week[0].previous.week
    return done[0].takeIf { first -> done.any { ledger.closing(it) != null } && ledger.book.weeks.none { it.week == first } }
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
    Screen({ Behind(); Heading("${week[0].short} to ${week[4].short}") }, { if (unfinished) { Button("Finish the week") { pit.page = Page.Week(week[0]) }; Gap(4) } }) {
        Ground {
            Block {
                Words(if (closings.isEmpty()) listOf(app("I haven’t"), mine("closed a day"), app("this week.")) else listOf(app("I kept my limits on"), mine("${closings.count { it.keptLimits }} of ${closings.size.of("day")}.")), 25, Modifier.padding(start = 14.dp, end = 14.dp, top = 11.dp, bottom = 13.dp))
                for (day in week) DayRow(pit, day)
            }
            if (note != null) Block { Told("One thing I’m changing", note.change, first = true) }
            val said = listOfNotNull(habit(pit, week), Pattern.streak(pit.store.signed, book.closings, pit.day).takeIf { it > 1 }?.let { listOf(app("I’ve opened and closed"), mine("$it days in a row.")) }) +
                Pattern.mistakes(book.trades).map { found -> listOf(app("When I ${found.tag.label}, I lost"), mine("${found.lost} of ${found.all}."), app("On my other trades,"), mine("${found.otherLost} of ${found.otherAll}.")) }
            if (said.isNotEmpty()) Block { said.forEachIndexed { i, words -> if (i > 0) Hair(); Words(words, 18, Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) } }
            if (before) Block { Detail("The week before", first = true) { pit.page = Page.TheWeek(week[0].previous.week[0]) } }
        }
    }
}

@Composable
private fun DayRow(pit: Pit, day: TradingDay) {
    val closing = pit.ledger.closing(day)
    val morning = pit.checkIn(day)
    val text = when {
        closing != null -> if (closing.traded) closing.outcome?.label ?: "" else "didn’t need a trade"
        day > pit.day -> ""
        day == pit.day -> "still open"
        else -> if (morning == null) "nothing written" else "never closed it"
    }
    val broke = closing != null && !closing.keptLimits
    // The day a limit broke is the one to look at, so it carries the red mark.
    Box(Modifier.marked(broke)) { Column { Detail(day.name, text, warns = broke, open = if (closing != null || morning != null) ({ pit.open(Page.Day(day)) }) else null) } }
}

/** What they said about the habit they chose, counted and not scored. */
private fun habit(pit: Pit, week: List<TradingDay>): List<Phrase>? {
    val answers = week.mapNotNull { pit.checkIn(it) }.filter { it.habitAnswer != null }
    val name = answers.lastOrNull()?.habit?.title?.lowercase() ?: return null
    val went = answers.count { it.habitAnswer == HabitAnswer.done }
    val later = answers.count { it.habitAnswer == HabitAnswer.later }
    return when {
        went + later == 0 -> null
        went == 0 -> listOf(app("I planned $name for after trading on"), mine("${later.of("day")}."))
        later == 0 -> listOf(app("I got $name in before trading on"), mine("${went.of("day")}."))
        else -> listOf(app("I got $name in before trading on"), mine("${went.of("day")},"), app("and planned it for after on"), mine("$later."))
    }
}

@Composable
fun WhatTheySayView() {
    val pit = LocalPit.current
    val closings = pit.ledger.book.closings
    val days = Pattern.days(pit.store.signed, closings).size
    val found = Pattern.find(pit.store.signed, closings)
    Screen({ Behind(); Heading("What my check-ins say") }) {
        Ground {
            val inside = Modifier.padding(horizontal = 14.dp, vertical = 12.dp)
            if (days < Pattern.checkInsNeeded) Block {
                Words(listOf(app("Not enough yet. I start comparing after"), mine("${Pattern.checkInsNeeded} closed days."), app("I have"), mine("$days.")), 22, inside)
                Row(inside.fillMaxWidth().height(4.dp), Arrangement.spacedBy(4.dp)) { for (i in 0 until Pattern.checkInsNeeded) Box(Modifier.weight(1f).fillMaxHeight().background(if (i < days) LocalLook.current.ink else LocalLook.current.line)) }
            } else if (found.isEmpty()) Block {
                val missing = Pattern.missing(pit.store.signed, closings)
                Words(if (missing != null) listOf(app("Nothing stands out yet."), mine(missing)) else listOf(app("Nothing stands out. Sleep, mood and arguments haven’t lined up with broken limits.")), 22, inside)
            } else {
                found.take(3).forEachIndexed { i, pattern ->
                    Block {
                        Words(listOf(app("${pattern.`when`} I broke my limits on"), mine("${pattern.broke} of ${pattern.days.of("day")}.")), if (i == 0) 34 else 22, inside)
                        Hair()
                        Words(listOf(app(pattern.otherwise), mine("${pattern.otherBroke} of ${pattern.otherDays}.")), 18, inside)
                    }
                }
                Pattern.late(pit.ledger.book.trades)?.let {
                    Block { Words(listOf(app("After 10:30 in New York I went off plan on"), mine("${it.off} of ${it.all.of("trade")}."), app("Before that,"), mine("${it.earlyOff} of ${it.earlyAll}.")), 18, inside) }
                }
                Ink(LocalSurface.current.soft) { Label("From $days closed days. They’re worked out on this phone.", 15, Modifier.padding(horizontal = 2.dp)) }
            }
        }
    }
}

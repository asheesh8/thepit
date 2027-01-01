package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Why
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.opens
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.promised
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.session
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.wait
import java.time.Duration
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
fun TodayView() {
    val state = LocalPit.current.state
    when (val page = state.page) {
        is DayState.Page.Holding -> HoldView(page.hold)
        is DayState.Page.Stopped -> StoppedView(page.why, state)
        DayState.Page.Open -> OpenDay(state)
        is DayState.Page.NotCheckedIn -> Morning(page.started)
        DayState.Page.NotTrading -> Resting()
        DayState.Page.Closed -> ClosedDay()
    }
}

private val written = DateTimeFormatter.ofPattern("MMMM d", Locale.US)
/** "January 15" */
val TradingDay.long: String get() = written.format(middle.atZone(newYork))

/** Today's name over whatever today has come to. */
@Composable
private fun Today(panel: @Composable ColumnScope.() -> Unit, top: @Composable ColumnScope.() -> Unit, above: Dp = 14.dp, blocks: @Composable ColumnScope.() -> Unit) {
    val day = LocalPit.current.day
    Screen({ TitleBar(day.name, day.long) }, panel, above) { Sheet(top, blocks) }
}

/** The time by the app's clock, looked at again every little while. */
@Composable
fun rememberNow(every: Long = 15_000): Instant {
    var now by remember { mutableStateOf(Clock.now) }
    LaunchedEffect(Unit) { while (true) { withContext(Dispatchers.Default) { delay(every) }; now = Clock.now } }
    return now
}

/** What the day is held to, as it was signed. It opens every answer. */
@Composable
fun SignedSlip(day: TradingDay) {
    val pit = LocalPit.current
    val checkIn = pit.checkIn(day) ?: return
    Slip("What I signed", LocalPlatform.current.time(checkIn.signedAt ?: return), checkIn.promised, checkIn.answers.size, pit.store.signed.indexOfFirst { it.day == day } + 1) { pit.open(Page.Signed(day)) }
}

/** Where the day stands between the sessions, or the news when it is close. */
@Composable
private fun Market() {
    val pit = LocalPit.current
    val now = rememberNow()
    val close = Release.close(pit.day, now)
    Block {
        if (close != null) Told("News", if (close.at > now) "${close.kind.title} in ${wait(now, close.at)}, at ${LocalPlatform.current.time(close.at)}." else "${close.kind.title} came out at ${LocalPlatform.current.time(close.at)}.", first = true) { pit.open(Page.News) }
        else Tap({ pit.open(Page.News) }, Modifier.fillMaxWidth(), says = "News and sessions. ${sessionsSaid(pit.day, now)}") {
            Row(Modifier.padding(horizontal = 14.dp, vertical = 9.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                SessionStrip(pit.day, now, Release.on(pit.day).firstOrNull { it.kind.isBig }?.at, Modifier.weight(1f))
                Chevron()
            }
        }
    }
}

/** The line they left themselves at the last close. */
@Composable
private fun LastNote(first: Boolean = true) {
    val pit = LocalPit.current
    pit.ledger.noteForToday(pit.day)?.let { (day, note) -> Told(if (day == pit.day.previous) "Last session I told myself" else "On ${day.short} I told myself", note, first) }
}

// Trading

@Composable
private fun OpenDay(state: DayState) {
    val pit = LocalPit.current
    Today({
        // As tall without the link as with it, so nothing moves after the first trade.
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { Short("Just traded? How did it go?", 16) }
            if (state.count > 0) Linked("Close the day", align = Alignment.CenterEnd) { pit.page = Page.Close(pit.day) }
        }
        // All three the same. A loss isn't the day's main event.
        Cells("Lost" to { pit.page = Page.Logging(Kind.lost) }, "Made" to { pit.page = Page.Logging(Kind.made) }, "Even" to { pit.page = Page.Logging(Kind.even) })
        Gap(4)
    }, {
        Huge(state.left.dollars, 132, Modifier.padding(top = 6.dp))
        Words(meaning(state), 24, Modifier.padding(top = 12.dp, bottom = 6.dp))
        pit.checkIn.stop?.let { stop ->
            val lost = pit.ledger.trades(pit.day).filter { it.lost }
            StopRuler(stop.loss, minOf(state.left, stop.loss), if (lost.size == 1 && state.left < stop.loss) "lost ${LocalPlatform.current.time(lost[0].at)}" else "")
        }
    }, above = 2.dp) {
        val account = state.account
        if (account != null && account.rule == LimitRule.unknown) Block {
            Said("I don’t know how ${account.name}’s limit moves, so I can’t warn you before it fails.")
            Foot("Add its rules") { pit.page = Page.Rules(account.id) }
        }
        SignedSlip(pit.day)
        Market()
        val warning = state.missing ?: if (account != null && account.rule == LimitRule.highestBalance && !account.isLocked) "${account.name} counts open profit, so it may have less room than I show." else null
        if (pit.ledger.noteForToday(pit.day) != null) Block { LastNote() }
        if (warning != null) Block { Said(warning) }
    }
}

private fun meaning(state: DayState): List<Phrase> {
    val trades = mine("${state.tradesLeft} more ${if (state.tradesLeft == 1) "trade" else "trades"}.")
    return when (state.nearest) {
        DayState.Nearest.stop -> listOf(app("left to lose today, in"), trades)
        DayState.Nearest.account -> listOf(app("is all ${state.account?.name ?: "the account"} has left, in"), trades)
        DayState.Nearest.daily -> listOf(app("left of the firm’s daily limit, in"), trades)
    }
}

// Not trading

private class Habitual(val name: String, val how: String)
private val three = listOf(
    Habitual("Check in", "Before I trade. About a minute. I set what I can lose and what I’m waiting for."),
    Habitual("Log each trade", "Ten seconds. Made or lost, and was it in the plan?"),
    Habitual("Close the day", "One line to myself for next time."),
)

@Composable
private fun Morning(started: Boolean) {
    val pit = LocalPit.current
    // Nothing signed, logged or closed yet: say what this app asks of them.
    val first = !started && pit.store.signed.isEmpty() && pit.ledger.book.run { trades.isEmpty() && closings.isEmpty() }
    Today({
        Button(if (started) "Finish checking in" else "Check in", onClick = pit::openCheckIn)
        val day = pit.unclosed
        if (day != null) Linked("Close ${if (day == pit.day) "today" else day.name}", Modifier.fillMaxWidth()) { pit.page = Page.Close(day) } else Gap(6)
    }, {
        if (first) Words(listOf(app("Three small things,"), mine("every trading day.")), 46, Modifier.padding(top = 10.dp))
        else Words(if (started) listOf(app("I haven’t"), mine("finished"), app("checking in.")) else listOf(app("I haven’t"), mine("checked in"), app("yet.")), 62, Modifier.padding(top = 10.dp))
    }) {
        if (first) Block {
            three.forEachIndexed { i, step ->
                if (i > 0) Hair()
                Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 15.dp), Arrangement.spacedBy(14.dp)) {
                    Ink(if (i == 0) LocalInk.current else LocalSurface.current.soft) { Box(Modifier.width(26.dp)) { OneLine("${i + 1}", 38.dp.fixed, weight = if (i == 0) Bold else Medium, tracking = -0.04f) } }
                    Column(Modifier.weight(1f)) { Label(step.name, 20, weight = Bold); Typed(step.how, 17) }
                }
            }
        }
        val change = pit.ledger.book.weeks.lastOrNull()?.change?.takeIf { it.isNotEmpty() }
        val note = pit.ledger.noteForToday(pit.day)
        if (note != null || change != null) Block {
            LastNote()
            if (change != null) Told("This week I’m changing one thing", change, first = note == null)
        }
        if (!first) Market()
    }
}

@Composable
private fun Resting() {
    val pit = LocalPit.current
    Today({
        Button("Close the day") { pit.page = Page.Close(pit.day) }
        Linked("I took a trade anyway", Modifier.fillMaxWidth()) { pit.page = Page.Logging(null) }
    }, {
        Words(listOf(app("I’m"), mine("not trading"), app("today.")), 68, Modifier.padding(top = 10.dp))
        Words(listOf(app("Sitting out counts as a day I kept my limits.")), 24, Modifier.padding(top = 12.dp))
    }) { SignedSlip(pit.day); Market() }
}

@Composable
private fun ClosedDay() {
    val pit = LocalPit.current
    val closing = pit.ledger.closing(pit.day)
    val trades = pit.ledger.trades(pit.day)
    Today({ Button("See the week", outlined = true) { pit.open(Page.TheWeek()) }; Gap(4) }, {
        Words(listOf(mine(pit.day.name), app("is closed.")), 68, Modifier.padding(top = 10.dp))
        Words(
            if (closing?.traded == true) listOf(app(if (trades.isEmpty()) "I traded and" else "I traded ${trades.size.times} and")) + closing.result
            else listOf(app("I didn’t trade, and I"), mine("kept my limits.")), 24, Modifier.padding(top = 12.dp),
        )
    }) {
        Block {
            if (trades.isNotEmpty()) Facts(Fact("Result", trades.net.signedDollars), Fact("Trades", "${trades.size}"), Fact("In the plan", "${trades.count { it.inPlan }} of ${trades.size}", warns = trades.any { !it.inPlan }), line = false)
            if (!closing?.note.isNullOrEmpty()) Told("I told myself next time", closing!!.note, first = trades.isEmpty())
            Detail("See the day", first = trades.isEmpty() && closing?.note.isNullOrEmpty()) { pit.open(Page.Day(pit.day)) }
        }
        Market()
    }
}

// Stopping

/** The thing to read. */
@Composable
private fun Red(content: @Composable () -> Unit) = Ink(LocalSurface.current.mark, content)

/** The promise, being kept. */
@Composable
private fun HoldView(hold: Hold) {
    val pit = LocalPit.current
    if (hold.promise == Promise.oneMicro) {
        Today({
            Button("I’ve dropped to one micro", onClick = pit::carryOn)
            Gap(10)
            Button("I’m done for today", outlined = true, onClick = pit::stop)
            Gap(4)
        }, {
            Red { Words(listOf(mine("One micro.")), 84, Modifier.padding(top = 10.dp)) }
            Words(why(hold), 30, Modifier.padding(top = 16.dp))
        }) { SignedSlip(pit.day) }
        return
    }
    fun left() = maxOf(0L, (Duration.between(Clock.now, hold.until).toMillis() + 999) / 1000)
    var left by remember(hold) { mutableStateOf(left()) }
    // It waits in real time, off the screen's own clock, which tests can stop and start.
    LaunchedEffect(hold) { while (true) { left = left(); if (left == 0L) break; withContext(Dispatchers.Default) { delay(250) } } }
    if (left > 0) Today({ Button("I’m done for today", outlined = true, onClick = pit::stop); Gap(4) }, {
        Red { Huge("%d:%02d".format(left / 60, left % 60), 146, Modifier.padding(top = 10.dp), says = "${left / 60} minutes ${left % 60} seconds left") }
        Words(why(hold), 30, Modifier.padding(top = 20.dp))
    }) {
        SignedSlip(pit.day)
        Block { Told("Waiting for me after", "The market will still be here.", first = true, weight = Medium) }
    } else Today({
        // Both are fine choices, so neither is bigger.
        Beside({ Button("Back to my plan", it, outlined = true, onClick = pit::carryOn) }, { Button("I’m done for today", it, outlined = true, onClick = pit::stop) })
        Gap(4)
    }, {
        Words(listOf(mine("That’s 15 minutes.")), 68, Modifier.padding(top = 10.dp))
        if (pit.checkIn.signedAt == null) Words(listOf(app("If I trade again, I check in first.")), 24, Modifier.padding(top = 12.dp))
    }) { SignedSlip(pit.day) }
}

private fun why(hold: Hold): List<Phrase> {
    val promise = mine("I ${hold.promise.words}.")
    val walk = mine("walk away for 15 minutes.")
    return when (hold.reason) {
        HoldReason.twoLosses -> if (hold.signed) listOf(app("Two losses in a row. I signed this:"), promise) else listOf(app("That’s two losses in a row, and I never checked in. I"), walk)
        HoldReason.moneyBack -> if (hold.signed) listOf(app("I want"), mine("my money back."), app("That’s when"), promise) else listOf(app("I want"), mine("my money back,"), app("and I never checked in. I"), walk)
    }
}

/** A limit was reached, and the page says so in red until the next session. Choosing to stop is said in plain ink. */
@Composable
private fun StoppedView(why: Why, state: DayState) {
    val pit = LocalPit.current
    val name = state.account?.name ?: "The account"
    val stop = pit.checkIn.stop
    Today({
        Button("Close the day") { pit.page = Page.Close(pit.day) }
        Linked("I took another trade", Modifier.fillMaxWidth()) { pit.page = Page.Logging(null) }
    }, {
        Ink(if (why.isLimit) LocalSurface.current.mark else LocalInk.current) { Words(listOf(mine(if (why == Why.account) "$name has nothing left." else "I’m done for today.")), if (why == Why.account) 60 else 84, Modifier.padding(top = 10.dp)) }
        Words(reason(why, state, name, stop?.label ?: ""), 24, Modifier.padding(top = 14.dp))
    }) {
        Block { Facts(Fact(if (state.net < 0) "Lost" else "Result", if (state.net < 0) abs(state.net).dollars else state.net.signedDollars, warns = state.net < 0 && why.isLimit), Fact("Trades", if (stop == null) "${state.count}" else "${state.count} of ${stop.trades}"), line = false) }
        SignedSlip(pit.day)
        Block { Told("Next session", "The market will still be here.", first = true, weight = Medium) }
    }
}

private fun reason(why: Why, state: DayState, name: String, stop: String): List<Phrase> {
    val missing = listOfNotNull(state.missing?.let { app(it) })
    return when {
        why == Why.loss && state.nearest == DayState.Nearest.daily -> listOf(app("$name reached"), mine("the firm’s daily limit."), app("It opens again next session.")) + missing
        why == Why.loss && state.net > state.low -> listOf(app("I said I’d stop at"), mine("$stop."), app("I was down"), mine("${abs(state.low).dollars},"), app("and winning some back doesn’t reopen the day."))
        else -> when (why) {
            Why.loss, Why.trades -> listOf(app("I said I’d stop at"), mine("$stop.")) + missing
            Why.reopened -> listOf(app("I closed the day, then"), mine("traded again."))
            Why.noTrade -> listOf(app("I said I"), mine("wouldn’t trade today."))
            Why.account -> listOf(app("If the firm shows something else, fix the balance in Accounts."))
            Why.chose -> listOf(app("I chose to stop."))
            Why.again -> listOf(app("I chose to stop, then"), mine("traded again."))
            Why.promised -> listOf(app("I signed this: if I lose two in a row, I"), mine("stop for the day."))
        }
    }
}

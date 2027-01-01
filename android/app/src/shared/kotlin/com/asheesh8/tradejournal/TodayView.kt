package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Why
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.outsidePlan
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.times
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.Duration
import kotlin.math.abs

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

/** "Signed 9:15 AM", which opens the morning's page. */
@Composable
private fun Signed(tappable: Boolean = true) {
    val pit = LocalPit.current
    val at = pit.checkIn.signedAt ?: return
    val text = "Signed ${LocalPlatform.current.time(at)}"
    if (tappable) Small(text) { pit.page = Page.CheckingIn } else Label(text, 15)
}

// Trading

@Composable
private fun OpenDay(state: DayState) {
    val pit = LocalPit.current
    Screen({ TopBar(pit.day.name) { Signed() } }, {
        Label("Just traded? Tell me how it went.", 16, Modifier.padding(bottom = 4.dp))
        // All three the same size. A loss isn't the day's main event.
        Ends {
            for ((label, kind) in listOf("Lost" to Kind.lost, "Made" to Kind.made, "Even" to Kind.even))
                Tap({ pit.page = Page.Logging(kind) }, Modifier.heightIn(min = 66.dp)) { OneLine(label, minOf(44.dp, LocalWidth.current / 7.8f).fixed) }
        }
        if (state.count > 0) Plain("Close the day") { pit.page = Page.Close(pit.day) }
        Rule(faint = true)
    }) {
        // The note shows in full or not at all: smaller on a short phone, gone when the text is very large.
        FirstThatFits({ Standing(state, tight = false, note = true) }, { Standing(state, tight = true, note = true) }) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) { Standing(state, tight = false, note = false) }
        }
    }
}

/** Shows the first of these that is no taller than the space, and [otherwise] when neither is. */
@Composable
private fun FirstThatFits(vararg options: @Composable () -> Unit, otherwise: @Composable () -> Unit) = SubcomposeLayout(Modifier.fillMaxSize()) { space ->
    val open = Constraints(minWidth = space.maxWidth, maxWidth = space.maxWidth)
    val fits = options.indices.firstOrNull { i -> subcompose("size $i", options[i]).sumOf { it.measure(open).height } <= space.maxHeight }
    val shown = subcompose("shown", if (fits == null) otherwise else options[fits]).map { it.measure(space) }
    layout(space.maxWidth, space.maxHeight) { shown.forEach { it.place(0, 0) } }
}

@Composable
private fun Standing(state: DayState, tight: Boolean, note: Boolean) {
    val pit = LocalPit.current
    Column(Modifier.fillMaxWidth().page(20.dp).padding(bottom = if (tight) 14.dp else 20.dp), Arrangement.spacedBy(if (tight) 10.dp else 18.dp)) {
        Huge(state.left.dollars, if (tight) 124 else 176, Modifier.padding(top = if (tight) 0.dp else 10.dp))
        Words(meaning(state), if (tight) 30 else 38)
        Rule(modifier = Modifier.padding(top = if (tight) 2.dp else 10.dp))
        // The plan, until a loss. Then the promise.
        val promise = pit.checkIn.promise
        Words(if (promise != null && pit.ledger.lossesInARow(pit.day) > 0) listOf(app("If I lose again, I"), mine("${promise.words}.")) else pit.checkIn.plan, if (tight) 22 else 26)
        val account = state.account
        if (account != null && account.rule == LimitRule.unknown) Tap({ pit.page = Page.Rules(account.id) }) {
            Words(listOf(app("I don’t know how ${account.name}’s limit moves, so I can’t warn you before it fails."), mine("Tell me its rules.")), 19)
        } else {
            val missing = state.missing
            val warning = missing ?: if (account != null && account.rule == LimitRule.highestBalance && !account.isLocked) "${account.name} counts open profit, so it may have less room than I show." else null
            if (warning != null) Words(listOf(app(warning)), 19)
        }
        val last = pit.ledger.noteForToday(pit.day)
        if (note && last != null) {
            Spacer(Modifier.weight(1f))
            Column(verticalArrangement = Arrangement.spacedBy(if (tight) 4.dp else 8.dp)) {
                Label(if (last.first == pit.day.previous) "Last session I told myself" else "On ${last.first.short} I told myself", 16)
                Words(listOf(mine(last.second.ended)), if (tight) 27 else 38)
            }
        }
    }
}

private fun meaning(state: DayState): List<Phrase> {
    val trades = mine("${state.tradesLeft.of("trade")}.")
    return when (state.nearest) {
        DayState.Nearest.stop -> listOf(app("is what I can still lose today, in"), trades)
        DayState.Nearest.account -> listOf(app("is all ${state.account?.name ?: "the account"} has left. I have"), trades)
        DayState.Nearest.daily -> listOf(app("is left of the firm’s daily limit. I have"), trades)
    }
}

// Not trading

@Composable
private fun Morning(started: Boolean) {
    val pit = LocalPit.current
    Screen({ TopBar(pit.day.name) }, {
        Shout(if (started) "Finish checking in" else "Check in", if (started) 40 else 56, pit::openCheckIn)
        pit.unclosed?.let { day -> Plain("Close ${if (day == pit.day) "today" else day.name}") { pit.page = Page.Close(day) } }
        Rule(faint = true)
    }) {
        Scrolling(18) {
            Words(if (started) listOf(app("I haven’t"), mine("finished"), app("checking in.")) else listOf(app("I haven’t"), mine("checked in"), app("yet.")), 80)
            pit.ledger.noteForToday(pit.day)?.let { (day, note) ->
                Words(listOf(app(if (day == pit.day.previous) "Last session I wrote:" else "On ${day.short} I wrote:"), mine(note.ended)), 28)
            }
            pit.ledger.book.weeks.lastOrNull()?.change?.takeIf { it.isNotEmpty() }?.let { Words(listOf(app("This week I’m changing one thing:"), mine(it.ended)), 28) }
        }
    }
}

@Composable
private fun Resting() {
    val pit = LocalPit.current
    Screen({ TopBar(pit.day.name) { Signed() } }, {
        Shout("Close the day", 44) { pit.page = Page.Close(pit.day) }
        Plain("I took a trade anyway") { pit.page = Page.Logging(null) }
        Rule(faint = true)
    }) {
        Scrolling(18) {
            Words(listOf(app("I’m"), mine("not trading"), app("today.")), 80)
            Words(listOf(app("Sitting out counts as a day I kept my limits.")), 28)
        }
    }
}

@Composable
private fun ClosedDay() {
    val pit = LocalPit.current
    val closing = pit.ledger.closing(pit.day)
    val trades = pit.ledger.trades(pit.day)
    Screen({ TopBar(pit.day.name) { Signed() } }, {
        Plain("See the week") { pit.show(Tab.review) }
        Rule(faint = true)
    }) {
        Scrolling(18) {
            Words(listOf(mine(pit.day.name), app("is closed.")), 80)
            Words(
                if (closing?.traded == true) listOf(app(if (trades.isEmpty()) "I traded and" else "I traded ${trades.size.times} and")) + closing.result + trades.outsidePlan
                else listOf(app("I didn’t trade, and I"), mine("kept my limits.")), 30,
            )
            if (!closing?.note.isNullOrEmpty()) Words(listOf(app("Next session:"), mine(closing!!.note.ended)), 30)
        }
    }
}

// Stopping

/** A full red page. Reading it is the point, so there is little to tap. */
@Composable
private fun RedPage(panel: @Composable ColumnScope.() -> Unit, content: @Composable ColumnScope.() -> Unit) = Ink(Color.White) {
    Column(Modifier.fillMaxSize().background(Red).belowClock()) {
        TopBar(LocalPit.current.day.name) { Signed(tappable = false) }
        Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).page(20.dp).padding(top = 6.dp), Arrangement.spacedBy(22.dp), content = content)
        Column(Modifier.fillMaxWidth().page().padding(top = 8.dp, bottom = 4.dp + bottomSpace())) { panel(); TabWords() }
    }
}

/** The promise, being kept. */
@Composable
private fun HoldView(hold: Hold) {
    val pit = LocalPit.current
    if (hold.promise == Promise.oneMicro) {
        RedPage({
            Main("I’ve dropped to one micro", onClick = pit::carryOn)
            Plain("I’m done for today", onClick = pit::stop)
        }) {
            Words(listOf(mine("One micro.")), 92)
            Words(why(hold), 36)
        }
        return
    }
    fun left() = maxOf(0L, (Duration.between(Clock.now, hold.until).toMillis() + 999) / 1000)
    var left by remember(hold) { mutableStateOf(left()) }
    // It waits in real time, off the screen's own clock, which tests can stop and start.
    LaunchedEffect(hold) { while (true) { left = left(); if (left == 0L) break; withContext(Dispatchers.Default) { delay(250) } } }
    if (left > 0) RedPage({
        Label("The market will still be here.", 20, Modifier.padding(bottom = 14.dp))
        Rule(faint = true)
        Plain("I’m done for today", onClick = pit::stop)
    }) {
        Huge("%d:%02d".format(left / 60, left % 60), 160, Modifier.padding(top = 4.dp), says = "${left / 60} minutes ${left % 60} seconds left")
        Words(why(hold), 36)
    } else RedPage({
        // Both are fine choices, so neither is bigger.
        Main("Back to my plan", onClick = pit::carryOn)
        Main("I’m done for today", Modifier.padding(vertical = 10.dp), onClick = pit::stop)
    }) {
        Words(listOf(mine("That’s 15 minutes.")), 80)
        Words(if (pit.checkIn.signedAt == null) listOf(app("If I trade again, I check in first.")) else pit.checkIn.plan, 32)
    }
}

private fun why(hold: Hold): List<Phrase> {
    val promise = mine("${hold.promise.words}.")
    val walk = mine("walk away for 15 minutes.")
    return when (hold.reason) {
        HoldReason.twoLosses -> if (hold.signed) listOf(app("I signed this: if I lose two in a row, I"), promise) else listOf(app("That’s two losses in a row, and I never checked in. I"), walk)
        HoldReason.moneyBack -> if (hold.signed) listOf(app("I want"), mine("my money back."), app("That’s when I"), promise) else listOf(app("I want"), mine("my money back,"), app("and I never checked in. I"), walk)
    }
}

/** A limit was reached, and the page stays red until the next session. Choosing to stop is a calm white page. */
@Composable
private fun StoppedView(why: Why, state: DayState) {
    val pit = LocalPit.current
    val name = state.account?.name ?: "The account"
    val panel: @Composable ColumnScope.() -> Unit = { Main("Close the day", Modifier.padding(bottom = 6.dp)) { pit.page = Page.Close(pit.day) } }
    val content: @Composable ColumnScope.() -> Unit = {
        Words(listOf(mine(if (why == Why.account) "$name has nothing left." else "I’m done for today.")), if (why == Why.account) 64 else 88)
        Words(reason(why, state, name, pit.checkIn.stop?.label ?: ""), 32)
    }
    if (why.isRed) RedPage(panel, content) else Screen({ TopBar(pit.day.name) }, panel) { Scrolling(22, content = content) }
}

private fun reason(why: Why, state: DayState, name: String, stop: String): List<Phrase> {
    val missing = listOfNotNull(state.missing?.let { app(it) })
    val trades = mine("${state.count.of("trade")}.")
    val result = if (state.net < 0) listOf(app("I’ve lost"), mine(abs(state.net).dollars), app("in"), trades) else listOf(app("I’ve taken"), trades)
    return when {
        why == Why.loss && state.nearest == DayState.Nearest.daily -> listOf(app("$name reached"), mine("the firm’s daily limit."), app("It opens again next session.")) + result + missing
        why == Why.loss && state.net > state.low -> listOf(app("I said I’d stop at"), mine("$stop."), app("I was down"), mine("${abs(state.low).dollars},"), app("and winning some back doesn’t reopen the day."))
        else -> when (why) {
            Why.loss, Why.trades -> listOf(app("I said I’d stop at"), mine("$stop.")) + result + missing
            Why.reopened -> listOf(app("I closed the day, then"), mine("traded again.")) + result
            Why.noTrade -> listOf(app("I said I"), mine("wouldn’t trade today.")) + result
            Why.account -> listOf(app("If the firm shows something else, fix the balance in Accounts."))
            Why.chose -> listOf(app("I chose to stop.")) + result
            Why.again -> listOf(app("I chose to stop, then"), mine("traded again.")) + result
            Why.promised -> listOf(app("I signed this: if I lose two in a row, I"), mine("stop for the day.")) + result
        }
    }
}

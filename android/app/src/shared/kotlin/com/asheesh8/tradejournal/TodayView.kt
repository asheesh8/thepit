package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Why
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.times
import java.time.Duration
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
        DayState.Page.Open -> OpenDayView(state)
        is DayState.Page.NotCheckedIn -> Morning(page.started)
        DayState.Page.NotTrading -> Resting()
        DayState.Page.Closed -> ClosedDay()
    }
}

private val written = DateTimeFormatter.ofPattern("MMMM d", Locale.US)
/** "January 15" */
val TradingDay.long: String
    get() = written.format(middle.atZone(newYork))

// Not trading

private class Habitual(val name: String, val how: String)

private val threeThings =
    listOf(
        Habitual("Check in", "Before I trade. I set what I can lose and what I’m waiting for."),
        Habitual("Log each trade", "Ten seconds. Made or lost, and was it in the plan?"),
        Habitual("Close the day", "One line to myself for next time."),
    )

@Composable
private fun Morning(started: Boolean) {
    val pit = LocalPit.current
    val book = pit.ledger.book
    val isFirstDay = !started && pit.store.signed.isEmpty() && book.trades.isEmpty() && book.closings.isEmpty()
    val now = rememberNow()
    val news = if (isFirstDay) null else Release.soon(pit.day, now)
    TodayPage(
        panel = {
            Button(if (started) "Finish checking in" else "Check in", onClick = pit::openCheckIn)
            val day = pit.unclosed
            if (day == null) Gap(6)
            else
                Linked("Close ${if (day == pit.day) "today" else day.name}", Modifier.fillMaxWidth()) {
                    pit.page = Page.Close(day)
                }
        },
        line = { if (news != null) NewsSoonLine(news, now) else if (!isFirstDay) NewsLine() },
        aside = {
            val oneChange = book.weeks.lastOrNull()?.change.orEmpty()
            val hasNote = pit.ledger.noteForToday(pit.day) != null
            when {
                // The line under it has the news, and one sentence is enough.
                news != null -> {}
                hasNote -> LastNote()
                oneChange.isNotEmpty() -> Aside("This week I’m changing one thing", oneChange)
            }
        },
    ) {
        when {
            isFirstDay -> ThreeThings()
            started -> Words(listOf(app("I haven’t"), mine("finished"), app("checking in.")), 62)
            else -> Words(listOf(app("I haven’t"), mine("checked in"), app("yet.")), 62)
        }
    }
}

/** What this app asks of someone who has never used it. */
@Composable
private fun ThreeThings() {
    Words(listOf(app("Three small things,"), mine("every trading day.")), 46, Modifier.padding(bottom = 18.dp))
    for (thing in threeThings) {
        Hair()
        Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 12.dp)) {
            Label(thing.name, 20, weight = Bold)
            Ink(LocalSurface.current.soft) { Typed(thing.how, 17) }
        }
    }
}

@Composable
private fun Resting() {
    val pit = LocalPit.current
    TodayPage(
        panel = {
            CloseTheDay()
            Linked("I took a trade anyway", Modifier.fillMaxWidth()) { pit.page = Page.Logging(null) }
        },
        line = { MyPlanLine() },
    ) {
        Words(listOf(app("I’m"), mine("not trading"), app("today.")), 68)
        Words(listOf(app("Sitting out counts as a day I kept my limits.")), 24, Modifier.padding(top = 12.dp))
    }
}

@Composable
private fun ClosedDay() {
    val pit = LocalPit.current
    val closing = pit.ledger.closing(pit.day)
    val trades = pit.ledger.trades(pit.day)
    val howItWent =
        if (closing?.traded != true) listOf(app("I didn’t trade, and I"), mine("kept my limits."))
        else listOf(app(if (trades.isEmpty()) "I traded and" else "I traded ${trades.size.times} and")) + closing.result
    TodayPage(
        panel = {
            Button("See the week", outlined = true) { pit.open(Page.TheWeek()) }
            Gap(4)
        },
        line = {
            TodayLine(Symbol.Book, "See the day", if (trades.isEmpty()) "" else trades.net.signedDollars) {
                pit.open(Page.Day(pit.day))
            }
        },
    ) {
        Words(listOf(mine(pit.day.name), app("is closed.")), 68)
        Words(howItWent, 24, Modifier.padding(top = 12.dp))
    }
}

// Stopping

/** The promise, being kept. */
@Composable
private fun HoldView(hold: Hold) {
    if (hold.promise == Promise.oneMicro) return OneMicro(hold)
    fun secondsLeft() = maxOf(0L, (Duration.between(Clock.now, hold.until).toMillis() + 999) / 1000)
    var left by remember(hold) { mutableStateOf(secondsLeft()) }
    // It waits in real time, off the screen's own clock, which tests can stop and start.
    LaunchedEffect(hold) {
        while (true) {
            left = secondsLeft()
            if (left == 0L) break
            withContext(Dispatchers.Default) { delay(250) }
        }
    }
    if (left > 0) Walking(hold, left) else WalkIsOver()
}

@Composable
private fun OneMicro(hold: Hold) {
    val pit = LocalPit.current
    TodayPage(
        panel = {
            Button("I’ve dropped to one micro", onClick = pit::carryOn)
            Gap(10)
            DoneForToday()
        },
        line = { MyPlanLine() },
    ) {
        Ink(LocalSurface.current.mark) { Words(listOf(mine("One micro.")), 84) }
        Words(why(hold), 28, Modifier.padding(top = 16.dp))
    }
}

@Composable
private fun Walking(hold: Hold, secondsLeft: Long) {
    val minutes = secondsLeft / 60
    val seconds = secondsLeft % 60
    TodayPage(panel = { DoneForToday() }, line = { MyPlanLine() }) {
        Ink(LocalSurface.current.mark) {
            Huge("%d:%02d".format(minutes, seconds), 146, says = "$minutes minutes $seconds seconds left")
        }
        Words(why(hold), 28, Modifier.padding(top = 20.dp))
    }
}

@Composable
private fun WalkIsOver() {
    val pit = LocalPit.current
    TodayPage(
        panel = {
            // Both are fine choices, so neither is bigger.
            Beside(
                { Button("Back to my plan", it, outlined = true, onClick = pit::carryOn) },
                { Button("I’m done for today", it, outlined = true, onClick = pit::stop) },
            )
            Gap(4)
        },
        line = { MyPlanLine() },
    ) {
        Words(listOf(mine("That’s 15 minutes.")), 68)
        if (pit.checkIn.signedAt == null)
            Words(listOf(app("If I trade again, I check in first.")), 24, Modifier.padding(top = 12.dp))
    }
}

@Composable
private fun DoneForToday() {
    Button("I’m done for today", outlined = true, onClick = LocalPit.current::stop)
    Gap(4)
}

private fun why(hold: Hold): List<Phrase> {
    val what =
        when (hold.reason) {
            HoldReason.twoLosses -> listOf(app("Two losses in a row."))
            HoldReason.moneyBack -> listOf(app("I want"), mine("my money back."))
        }
    val promise =
        when (hold.promise) {
            Promise.walkAway -> "walk away."
            else -> "${hold.promise.words}."
        }
    return what +
        if (hold.signed) listOf(mine("I said I’d $promise"))
        else listOf(app("I never checked in, so"), mine("I walk away."))
}

/** The day is over. Stopping where I said I would went right, so only the words about going past it are red. */
@Composable
private fun StoppedView(why: Why, state: DayState) {
    val pit = LocalPit.current
    val accountName = state.account?.name ?: "The account"
    val isAccountGone = why == Why.account
    val headline = if (isAccountGone) "$accountName has nothing left." else "I’m done for today."
    val surface = LocalSurface.current
    // On a narrow phone it still stands on two lines.
    val headlineSize = minOf(84, (LocalWidth.current.value * 0.225f).toInt())
    TodayPage(
        // A trade past the limit is logged from Journal. Here the day is over.
        panel = { CloseTheDay() },
        line = { MyPlanLine() },
    ) {
        Ink(if (isAccountGone) surface.mark else surface.ink) {
            Words(listOf(mine(headline)), if (isAccountGone) 60 else headlineSize)
        }
        val stop = pit.checkIn.stop
        val past = if (stop == null) null else pastTheStop(stop, pit.ledger.trades(pit.day))
        Words(reason(why, state, accountName, stop?.label ?: "", past), 24, Modifier.padding(top = 14.dp))
    }
}

/** What went past the signed stop, or nothing when the day ended at it. */
private fun pastTheStop(stop: Stop, trades: List<Trade>): Phrase? {
    val words =
        when (Closing.broken(trades, stop)) {
            Limits.pastLoss -> "I was down ${abs(trades.low).dollars}."
            Limits.tooMany -> "I took ${trades.size}."
            else -> return null
        }
    return Phrase(words, bold = true, warns = true)
}

private fun tradedAnyway(words: String) = Phrase(words, bold = true, warns = true)

private fun reason(why: Why, state: DayState, name: String, stop: String, past: Phrase?): List<Phrase> {
    val missing = listOfNotNull(state.missing?.let { app(it) })
    return when {
        why == Why.loss && state.nearest == DayState.Nearest.daily ->
            listOf(app("$name reached"), mine("the firm’s daily limit."), app("It opens again next session.")) + missing
        why == Why.loss && state.net > state.low ->
            listOf(
                app("I said I’d stop at"),
                mine("$stop."),
                app("I was down"),
                Phrase("${abs(state.low).dollars},", bold = true, warns = past != null),
                app("and winning some back doesn’t reopen the day."),
            )
        else ->
            when (why) {
                Why.loss,
                Why.trades -> listOf(app("I said I’d stop at"), mine("$stop.")) + listOfNotNull(past) + missing
                Why.reopened -> listOf(app("I closed the day, then"), tradedAnyway("traded again."))
                Why.noTrade -> listOf(app("I said I wouldn’t trade today, then"), tradedAnyway("traded."))
                Why.account -> listOf(app("If the firm shows something else, fix the balance in Accounts."))
                Why.chose -> listOf(app("I chose to stop."))
                Why.again -> listOf(app("I chose to stop, then"), tradedAnyway("traded again."))
                Why.promised -> listOf(app("I signed this: if I lose two in a row, I"), mine("stop for the day."))
            }
    }
}

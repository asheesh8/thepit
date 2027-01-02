package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.Why
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Words
import kotlin.math.abs

@Composable
fun DoneForToday() {
    Button("I’m done for today", outlined = true, onClick = LocalPit.current::stop)
    Gap(4)
}

/** The day is over. Stopping where I said I would went right, so only the words about going past it are red. */
@Composable
fun StoppedView(why: Why, state: DayState) {
    val pit = LocalPit.current
    val accountName = state.account?.name ?: "The account"
    val isAccountGone = why == Why.Account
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
            Limits.PastLoss -> "I was down ${abs(trades.low).dollars}."
            Limits.TooMany -> "I took ${trades.size}."
            else -> return null
        }
    return Phrase(words, bold = true, warns = true)
}

private fun tradedAnyway(words: String) = Phrase(words, bold = true, warns = true)

private fun reason(why: Why, state: DayState, name: String, stop: String, past: Phrase?): List<Phrase> {
    val missing = listOfNotNull(state.missing?.let { app(it) })
    return when {
        why == Why.Loss && state.nearest == DayState.Nearest.Daily ->
            listOf(app("$name reached"), mine("the firm’s daily limit."), app("It opens again next session.")) + missing
        why == Why.Loss && state.net > state.low ->
            listOf(
                app("I said I’d stop at"),
                mine("$stop."),
                app("I was down"),
                Phrase("${abs(state.low).dollars},", bold = true, warns = past != null),
                app("and winning some back doesn’t reopen the day."),
            )
        else ->
            when (why) {
                Why.Loss,
                Why.Trades -> listOf(app("I said I’d stop at"), mine("$stop.")) + listOfNotNull(past) + missing
                Why.Reopened -> listOf(app("I closed the day, then"), tradedAnyway("traded again."))
                Why.NoTrade -> listOf(app("I said I wouldn’t trade today, then"), tradedAnyway("traded."))
                Why.Account -> listOf(app("If the firm shows something else, fix the balance in Accounts."))
                Why.Chose -> listOf(app("I chose to stop."))
                Why.Again -> listOf(app("I chose to stop, then"), tradedAnyway("traded again."))
                Why.Promised -> listOf(app("I signed this: if I lose two in a row, I"), mine("stop for the day."))
            }
    }
}

package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Words
import java.time.format.DateTimeFormatter
import java.util.Locale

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
        Words(listOf(app("The day is"), mine("closed.")), 68)
        Words(howItWent, 24, Modifier.padding(top = 12.dp))
    }
}

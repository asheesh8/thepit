package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.findPictureOverApp
import com.asheesh8.tradejournal.navigation.Kind
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Cells
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.stacked
import java.time.Instant

/**
 * Today, while there is still something left to lose.
 *
 * It answers one question, how much, and takes one answer, how the trade went. Everything else waits behind "My plan".
 */
@Composable
fun OpenDayView(state: DayState) {
    val pit = LocalPit.current
    val now = rememberNow()
    val newYorkCloses = Session.NewYork.hours(pit.day)?.closes
    val isOver = newYorkCloses != null && now >= newYorkCloses
    val isLimitUnknown = state.account?.rule == LimitRule.Unknown
    val news = if (isLimitUnknown || state.missing != null) null else Release.soon(pit.day, now)
    // With the largest text only the bottom line is sure to be seen, so the news and the plan change places.
    val newsGoesLast = stacked && news != null && !isOver
    TodayPage(
        panel = { HowDidItGo() },
        line = {
            when {
                isOver -> CloseAndMyPlanLines()
                news != null && newsGoesLast -> NewsSoonLine(news, now)
                else -> MyPlanLine()
            }
        },
        aside = {
            if (newsGoesLast)
                Aside("My plan", pit.checkIn.waitingFor ?: "not trading today") { pit.open(Page.Signed(pit.day)) }
            else WorthKnowing(state, news, now, isOver)
        },
    ) { height ->
        val isShort = height < 340.dp
        val isNumberSmaller = newsGoesLast || (stacked && isOver && isShort)
        Huge(state.left.dollars, if (isNumberSmaller) 96 else 156)
        Words(meaning(state), 24, Modifier.padding(top = 14.dp))
        val stop = pit.checkIn.stop
        // Until something is lost or made, the ruler would only repeat the number.
        val isRulerNeeded = state.net != 0 && !stacked
        // The second line after New York closes takes the ruler's place on a short phone.
        val isRoomForRuler = !isOver || !isShort
        // The small picture of a call stands where the ruler would be.
        val isPlaceFree = findPictureOverApp() == null
        if (stop != null && isRulerNeeded && isRoomForRuler && isPlaceFree) {
            Gap(24)
            StopRuler(stop.loss, minOf(state.left, stop.loss))
        }
    }
}

/** After New York has closed with trades left, the day can be closed and the plan still opens. */
@Composable
private fun CloseAndMyPlanLines() {
    val pit = LocalPit.current
    Column {
        TodayLine(Symbol.PlanDone, "Close the day", "") { pit.page = Page.Close(pit.day) }
        // What the plan says would fill a small screen in the largest text. It is one tap away.
        if (stacked) TodayLine(Symbol.Plan, "My plan", "") { pit.open(Page.Signed(pit.day)) } else MyPlanLine()
    }
}

private fun meaning(state: DayState): List<Phrase> {
    val trades = mine("${state.tradesLeft} more ${if (state.tradesLeft == 1) "trade" else "trades"}.")
    return when (state.nearest) {
        DayState.Nearest.Stop -> listOf(app("left to lose today, in"), trades)
        DayState.Nearest.Account -> listOf(app("is all ${state.account?.name ?: "the account"} has left, in"), trades)
        DayState.Nearest.Daily -> listOf(app("left of the firm’s daily limit, in"), trades)
    }
}

/** The one other thing worth knowing now, or nothing. Never two: the number is what this page is for. */
@Composable
private fun WorthKnowing(state: DayState, news: Release?, now: Instant, isOver: Boolean) {
    val pit = LocalPit.current
    val account = state.account
    val missing = state.missing
    when {
        account != null && account.rule == LimitRule.Unknown ->
            Aside("I can’t warn you before ${account.name} fails", "Add its rules") { pit.open(Page.Rules(account.id)) }
        missing != null -> Aside("Why it’s this low", missing)
        news != null -> NewsSoon(news, now)
        // Last session's advice is for before the first trade, while there is still a market to trade.
        state.count == 0 && !isOver -> LastNote()
    }
}

/** All three the same size. A loss isn't the day's main event. */
@Composable
private fun HowDidItGo() {
    val pit = LocalPit.current
    Short(if (stacked) "How did it go?" else "Just traded? How did it go?", 16, Modifier.padding(bottom = 12.dp))
    Cells(
        "Lost" to { pit.page = Page.Logging(Kind.Lost) },
        "Made" to { pit.page = Page.Logging(Kind.Made) },
        "Even" to { pit.page = Page.Logging(Kind.Even) },
    )
    Gap(4)
}

@Composable
fun CloseTheDay() {
    val pit = LocalPit.current
    Button("Close the day") { pit.page = Page.Close(pit.day) }
    Gap(4)
}

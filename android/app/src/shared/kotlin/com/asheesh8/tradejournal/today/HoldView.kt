package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Words
import java.time.Duration
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The promise, being kept. */
@Composable
fun HoldView(hold: Hold) {
    if (hold.promise == Promise.OneMicro) return OneMicro(hold)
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
        Words(explainHold(hold), 28, Modifier.padding(top = 16.dp))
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
        Words(explainHold(hold), 28, Modifier.padding(top = 20.dp))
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

private fun explainHold(hold: Hold): List<Phrase> {
    val what =
        when (hold.reason) {
            HoldReason.TwoLosses -> listOf(app("Two losses in a row."))
            HoldReason.MoneyBack -> listOf(app("I want"), mine("my money back."))
        }
    val promise =
        when (hold.promise) {
            Promise.WalkAway -> "walk away."
            else -> "${hold.promise.words}."
        }
    return what +
        if (hold.signed) listOf(mine("I said I’d $promise"))
        else listOf(app("I never checked in, so"), mine("I walk away."))
}

package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.pause
import com.asheesh8.tradejournal.shared.stacked
import java.time.Duration
import java.time.Instant

/** The trader looks at something else during a call, and a strip at the top says that it goes on. */
val Calls.isInStrip
    get() = call != null && !isOpen

/**
 * The calls, for a part of the page that is drawn again after every change to them. Passing them on as a parameter
 * would not do that, because they stay the same object.
 */
@Composable fun currentCalls(): Calls = LocalPit.current.calls ?: error("No calls")

/** The app, with the call over it or in a strip above it. */
@Composable
fun UnderCalls(app: @Composable () -> Unit) {
    val calls = LocalPit.current.calls
    val emptyRoom = remember { CallPictureRoom() }
    val hasStrip = calls?.isInStrip == true
    val isCovered = calls?.isOpen == true
    val hasCall = calls?.call != null
    // The next call's picture starts where the page has room again.
    LaunchedEffect(hasCall) { if (!hasCall) emptyRoom.moved = null }
    Box(Modifier.fillMaxSize()) {
        // What lies under a call can't be read aloud or tapped.
        Column(Modifier.fillMaxSize().then(if (isCovered) Modifier.clearAndSetSemantics {} else Modifier)) {
            if (hasStrip) CallStrip()
            val room = Modifier.weight(1f).fillMaxWidth()
            // The strip already leaves room for the clock.
            Box(if (hasStrip) room.consumeWindowInsets(WindowInsets.statusBars) else room) {
                CompositionLocalProvider(LocalCallPictureRoom provides emptyRoom) { app() }
            }
        }
        findPictureOverApp()?.let { SmallCallPicture(it, emptyRoom) }
        if (isCovered) CallView()
    }
}

@Composable
private fun CallStrip() {
    val calls = currentCalls()
    val call = calls.call ?: return
    val look = LocalLook.current
    val stage = call.stage
    val open = { if (call.hasEnded) calls.dismiss() else calls.isOpen = true }
    Ink(look.onInk) {
        Tap(
            open,
            Modifier.fillMaxWidth().background(look.on).belowClock().page(),
            tag = "call strip",
        ) {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Short(describe(call), 16, weight = Bold) }
                if (stage is Call.Talking) Elapsed(stage.since)
                // With large text only the name and the time fit, and the whole strip is the
                // button.
                if (!call.hasEnded && !stacked)
                    Short(if (stage == Call.Incoming) "Open" else "Go back", 16, weight = Bold)
            }
        }
    }
}

private fun describe(call: Call): String {
    val name = call.room.name
    return when (val stage = call.stage) {
        is Call.Incoming -> "$name is calling"
        is Call.Ringing -> "Calling $name"
        is Call.Ended -> stage.why
        else -> "On a call with $name"
    }
}

/** How long the call has gone on. */
@Composable
fun Elapsed(since: Instant, size: Int = 16, weight: FontWeight = Bold) {
    fun count() = Duration.between(since, Clock.now).seconds.coerceAtLeast(0)
    var seconds by remember(since) { mutableStateOf(count()) }
    LaunchedEffect(since) {
        while (true) {
            pause(seconds = 1)
            seconds = count()
        }
    }
    Short(formatLength(seconds), size, weight = weight)
}

/** "4:12", or "1:04:12" after an hour. */
private fun formatLength(seconds: Long): String {
    val minutes = seconds / 60 % 60
    val rest = "%02d".format(seconds % 60)
    return if (seconds < 3600) "$minutes:$rest" else "%d:%02d:%s".format(seconds / 3600, minutes, rest)
}

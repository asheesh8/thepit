package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalMargin
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Medium
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap

/** The call itself: who is in it, how long it goes on, and everything I can do about it in one place. */
@Composable
fun TalkingView(call: Call, write: () -> Unit) {
    val calls = currentCalls()
    var hasMore by remember { mutableStateOf(false) }
    val media = calls.media as? ShownMedia
    val leave = { calls.isOpen = false }
    LocalPlatform.current.Back(true) { if (hasMore) hasMore = false else leave() }
    CallPage(
        panel = {
            if (hasMore) MoreOptions(call, media, write) { hasMore = false } else Switches(call)
        }
    ) {
        TalkingTop(leave) { hasMore = !hasMore }
        val screen = media?.pictures?.lastOrNull { it.isScreen }
        when {
            screen != null -> SharedScreen(call, screen)
            call.room.isGroup -> PeopleInGroup(call)
            else -> OneFace(call)
        }
    }
}

@Composable
private fun TalkingTop(leave: () -> Unit, openMore: () -> Unit) =
    Row(
        Modifier.fillMaxWidth().padding(start = LocalMargin.current - 6.dp, end = LocalMargin.current),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f).padding(end = 12.dp)) {
            Tap(leave, says = "Keep using the app") {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Chevron(back = true)
                    Short("Keep using the app", 17, weight = Bold)
                }
            }
        }
        Tap(openMore, says = "More", align = Alignment.CenterEnd) {
            Short("More", 17, weight = Bold)
        }
    }

/** What I need less often than the microphone. */
@Composable
private fun MoreOptions(call: Call, media: ShownMedia?, write: () -> Unit, close: () -> Unit) {
    val notes = "Notes" to write
    val turn =
        "Turn the camera around" to
            {
                media?.turnCameraAround()
                close()
            }
    val calls = currentCalls()
    val pit = LocalPit.current
    val show =
        "Show my screen" to
            {
                pit.work { calls.showScreen() }
                close()
            }
    val options = listOfNotNull(show.takeIf { calls.canShowScreen }, notes, turn.takeIf { call.isCameraOn })
    Options(*options.toTypedArray(), close = close)
}

fun Modifier.describe(words: String) = clearAndSetSemantics { contentDescription = words }

fun describeCall(calls: Calls, call: Call): String {
    val isGroup = call.room.isGroup
    return when (call.stage) {
        Call.Ringing -> "Calling"
        is Call.Talking ->
            when {
                isGroup -> "${calls.people.size} people"
                call.isShowingScreen -> "I’m showing my screen"
                else -> "On a call"
            }
        else -> if (isGroup) "Nobody else is here yet" else "Connecting"
    }
}

@Composable
fun CallStatus(words: String, call: Call) =
    Ink(LocalLook.current.soft) {
        Row {
            val stage = call.stage
            Short(if (stage is Call.Talking) "$words, " else words, 17)
            if (stage is Call.Talking) Elapsed(stage.since, 17, Medium)
        }
    }

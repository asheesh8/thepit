package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Photo
import com.asheesh8.tradejournal.navigation.nameHere
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page

/** The page of a call, from the ringing until the notes are dealt with. It lies over the whole app. */
@Composable
fun CallView() {
    val calls = currentCalls()
    var isWriting by rememberSaveable(calls.call?.id) { mutableStateOf(false) }
    val focus = LocalFocusManager.current
    LaunchedEffect(Unit) { focus.clearFocus() }
    // A tap on this page is never a tap on what lies under it.
    Box(Modifier.fillMaxSize().background(LocalLook.current.paper).pointerInput(Unit) {}) {
        val call = calls.call
        val stage = call?.stage
        when {
            call == null -> calls.notes.waiting.firstOrNull()?.let { KeptNotesView(it) }
            stage == Call.Incoming -> RingingView(call)
            stage is Call.Ended -> EndedView(call, stage)
            isWriting -> CallNotesView(call.room.name) { isWriting = false }
            else -> TalkingView(call) { isWriting = true }
        }
    }
}

/** The page above, and what can be done about it on the panel. */
@Composable
fun CallPage(
    question: String? = null,
    panel: @Composable ColumnScope.() -> Unit,
    page: @Composable ColumnScope.() -> Unit,
) {
    Column(Modifier.fillMaxSize().belowClock()) {
        Column(Modifier.weight(1f).fillMaxWidth(), content = page)
        Hair()
        Tray(question, top = 14.dp, content = panel)
    }
}

@Composable
private fun RingingView(call: Call) {
    val calls = currentCalls()
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    platform.Back(true) { calls.isOpen = false }
    CallPage(
        "My camera stays off until I turn it on.",
        panel = {
            val tall = Modifier.heightIn(min = 72.dp)
            Beside(
                { Button("Not now", it.then(tall), outlined = true) { calls.decline() } },
                { Button("Answer", it.then(tall)) { pit.work { calls.answer() } } },
            )
            Gap(10)
        },
    ) {
        Caller(
            call,
            listOf(mine(call.room.name), app("is calling.")),
            above = "${platform.appName} call",
        )
    }
}

@Composable
private fun EndedView(call: Call, end: Call.Ended) {
    val calls = currentCalls()
    LocalPlatform.current.Back(true) { calls.dismiss() }
    if (end.how == Call.Ending.NoAnswer) return NoAnswerView(call)
    CallPage(
        panel = {
            Button("Done") { calls.dismiss() }
            Gap(10)
        }
    ) {
        Caller(call, listOf(mine(end.why)))
    }
}

/** I may want to try again or write, so this page waits for me. */
@Composable
private fun NoAnswerView(call: Call) {
    val calls = currentCalls()
    val pit = LocalPit.current
    CallPage(
        panel = {
            Beside(
                { Button("Call again", it) { pit.work { calls.start(call.room) } } },
                {
                    Button("Message", it, outlined = true) {
                        calls.dismiss()
                        pit.openChat(call.room.id)
                    }
                },
            )
            Gap(10)
        }
    ) {
        BackBar(pit.nameHere, calls::dismiss)
        Caller(call, listOf(mine(call.room.name), app("didn’t answer.")))
    }
}

/** Who it is, in words and with their face. */
@Composable
private fun Caller(call: Call, phrases: List<Phrase>, above: String? = null) {
    val scale = LocalScale.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).page(20.dp).padding(top = 36.dp * scale)) {
        if (above != null) Ink(LocalLook.current.soft) { Label(above, 17) }
        Words(phrases, if (phrases.size == 1) 38 else 56, heading = true)
        Gap(22)
        if (!call.room.isGroup) Photo(call.room.name, call.room.other?.photo, 200.dp * scale)
        Gap(20)
    }
}

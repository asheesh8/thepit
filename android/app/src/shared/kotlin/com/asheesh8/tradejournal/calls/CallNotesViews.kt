package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.CallNotes
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.notices.Quiet
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalMargin
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.bottomSpace
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style

/** Where I write during the call. The call goes on. */
@Composable
fun CallNotesView(with: String, close: () -> Unit) {
    val notes = currentCalls().notes
    LocalPlatform.current.Back(true, close)
    Column(Modifier.fillMaxSize().belowClock()) {
        BackBar("Call", close)
        Heading("My notes", "Call with $with")
        Hair()
        PageToWriteOn(
            "Call notes",
            "What do I want to remember?",
            notes.words,
            Modifier.weight(1f),
            startsTyping = true,
        ) {
            notes.words = it
        }
        Hair()
        val edge = Modifier.page().padding(top = 12.dp, bottom = 12.dp + bottomSpace())
        Ink(LocalLook.current.soft) {
            Label("Only I can see this. After the call I can send it to the chat.", 15, edge)
        }
    }
}

/** After the call the notes go to the chat or nowhere. */
@Composable
fun KeptNotesView(notes: CallNotes) {
    val notebook = currentCalls().notes
    val pit = LocalPit.current
    // The notes wait for an answer, so Back doesn't leave them.
    LocalPlatform.current.Back(true) {}
    CallPage(
        panel = {
            val canAnswer = !notebook.isSending
            val send = if (canAnswer) "Send it to the chat" else "Sending"
            Button(send, enabled = canAnswer) { pit.work { notebook.send(notes) } }
            Gap(10)
            Button("Throw it away", outlined = true, enabled = canAnswer) {
                notebook.throwAway(notes)
            }
            Gap(10)
        }
    ) {
        Gap(14)
        Heading("Call over", describeLength(notes))
        Ground {
            Group("My notes")
            Block { Said(notes.words, 19) }
            Quiet("Only I can see this unless I send it.")
            if (notebook.hasFailed) Block(marked = true) { Said("That didn’t send. Is there a connection?") }
        }
    }
}

private fun describeLength(notes: CallNotes): String {
    val name = notes.room.name
    val seconds = notes.seconds ?: return "With $name"
    return if (seconds < 60) "Under a minute with $name" else "${(seconds / 60).toInt().of("minute")} with $name"
}

/** A whole page to write on, like paper. */
@Composable
fun PageToWriteOn(
    name: String,
    hint: String,
    text: String,
    modifier: Modifier = Modifier,
    startsTyping: Boolean = false,
    enabled: Boolean = true,
    write: (String) -> Unit,
) {
    val look = LocalLook.current
    val focus = remember { FocusRequester() }
    val letters = style(20.sp, Regular).copy(lineHeight = 1.3.em)
    BasicTextField(
        text,
        write,
        modifier
            .fillMaxWidth()
            .background(look.card)
            .padding(horizontal = LocalMargin.current - 4.dp, vertical = 14.dp)
            .focusRequester(focus)
            .semantics { contentDescription = name },
        enabled = enabled,
        textStyle = letters,
        cursorBrush = SolidColor(look.mark),
        keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences),
        decorationBox = { typed ->
            Box {
                if (text.isEmpty()) BasicText(hint, style = letters.copy(color = look.soft))
                typed()
            }
        },
    )
    if (startsTyping) LaunchedEffect(Unit) { focus.requestFocus() }
}

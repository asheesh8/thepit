package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.asheesh8.tradejournal.rules.app

/** What a [WritingPage] asks for. */
class Question(
    /** Starts the sentence, in thin words. */
    val opening: String,
    /** Shown in gray until something is typed. */
    val example: String,
    /** How many letters fit. */
    val limit: Int,
    val note: String? = null,
    /** A web address is typed without capitals and without corrections. */
    val isAddress: Boolean = false,
)

/**
 * A page for writing one thing. It opens with a few thin words, and the trader finishes the
 * sentence in bold.
 */
@Composable
fun WritingPage(
    /** Stands at the top left when there is no step to go back to. */
    name: String,
    question: Question,
    text: String,
    write: (String) -> Unit,
    cancel: () -> Unit,
    back: (() -> Unit)? = null,
    panel: @Composable ColumnScope.() -> Unit,
) {
    LocalPlatform.current.Back(true, back ?: cancel)
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        TopBar(if (back != null) "Back" else name, back) { Small("Cancel", onClick = cancel) }
        Column(
            Modifier.fillMaxWidth()
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .page(20.dp)
                .padding(bottom = 20.dp)
        ) {
            Words(listOf(app(question.opening)), 40)
            LargeTextField(question, text, write)
            if (question.note != null)
                Ink(LocalSurface.current.soft) {
                    Label(question.note, 17, Modifier.padding(top = 20.dp))
                }
        }
        Tray(top = 12.dp) { panel() }
    }
}

/** Typing straight onto the page. The words get smaller as there are more of them. */
@Composable
private fun LargeTextField(question: Question, text: String, write: (String) -> Unit) {
    val focus = remember { FocusRequester() }
    val size =
        when {
            text.length < 32 -> 40
            text.length < 80 -> 30
            else -> 20
        }
    val letters = style(grownSize(size).dp.fixed, Bold, -0.025f).copy(lineHeight = 1.1.em)
    BasicTextField(
        text,
        // It is one sentence, so Return doesn't start a new line.
        { write(it.replace("\n", "").take(question.limit)) },
        Modifier.fillMaxWidth().padding(top = 6.dp).focusRequester(focus).semantics {
            contentDescription = question.example
        },
        textStyle = letters,
        cursorBrush = SolidColor(LocalSurface.current.mark),
        keyboardOptions = keyboardFor(question),
        decorationBox = { typed ->
            Box {
                if (text.isEmpty())
                    Ink(LocalSurface.current.soft) {
                        BasicText(question.example, style = letters.copy(color = LocalInk.current))
                    }
                typed()
            }
        },
    )
    LaunchedEffect(Unit) { focus.requestFocus() }
}

/** The sentence has already begun, so no keyboard starts with a capital. */
private fun keyboardFor(question: Question) =
    KeyboardOptions(
        KeyboardCapitalization.None,
        autoCorrect = !question.isAddress,
        keyboardType = if (question.isAddress) KeyboardType.Uri else KeyboardType.Text,
        imeAction = ImeAction.Done,
    )

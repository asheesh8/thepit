package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The panel that holds the answers. It reaches under the gesture bar, or sits on top of the keyboard. */
@Composable
fun Tray(question: String? = null, top: Dp = 22.dp, content: @Composable ColumnScope.() -> Unit) =
    On(LocalLook.current.onPanel) {
        Column(
            Modifier.fillMaxWidth()
                .background(LocalSurface.current.back)
                .page()
                .padding(top = top, bottom = 4.dp + bottomSpace())
        ) {
            if (question != null) Label(question, 16, Modifier.padding(bottom = 8.dp).semantics { heading() })
            content()
        }
    }

/** One answer, in large words. */
@Composable
fun Answer(label: String, size: Int, height: Int, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val scale = LocalScale.current
    val line = LocalSurface.current.line
    // A thin line under each answer, so it's plain where one ends.
    Tap(
        onClick,
        modifier.fillMaxWidth().heightIn(min = maxOf(48.dp, (height * scale).dp)).drawBehind {
            drawRect(line, Offset(0f, this.size.height - 1.dp.toPx()), Size(this.size.width, 1.dp.toPx()))
        },
    ) {
        OneLine(label, (size * maxOf(scale, 0.8f)).dp.fixed)
    }
}

/** The one button a page is waiting for. */
@Composable
fun Main(label: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val on = LocalSurface.current
    val look = if (enabled) Modifier.background(on.button) else Modifier.border(2.dp, on.button)
    Tap(
        onClick,
        modifier.fillMaxWidth().heightIn(min = 58.dp).then(look).padding(horizontal = 12.dp),
        enabled = enabled,
        align = Alignment.Center,
    ) {
        Ink(if (enabled) on.buttonInk else on.button) { OneLine(label, 21.sp, tracking = 0f) }
    }
}

/** Two answers to a line. */
@Composable
fun <T> Pairs(items: List<T>, item: @Composable (T, Modifier) -> Unit) =
    items.chunked(2).forEach { pair ->
        Row(Modifier.fillMaxWidth()) {
            pair.forEach { item(it, Modifier.weight(1f)) }
            if (pair.size == 1) Box(Modifier.weight(1f))
        }
    }

/** A big number with minus and plus. Tap the number to type it. */
@Composable
fun Counter(
    value: Int,
    shown: String,
    caption: String,
    step: Int,
    range: IntRange,
    width: Dp,
    type: () -> Unit,
    set: (Int) -> Unit,
) {
    val scale = LocalScale.current
    Column {
        Tap(type, Modifier.fillMaxWidth(), says = "Type $caption, now $shown", tag = "type $caption") {
            Huge(shown, (78 * maxOf(scale, 0.75f)).toInt(), width = width)
        }
        // As tall as the text would be at full size, so both pairs of buttons stay level when one caption shrinks.
        Box(
            Modifier.padding(top = 4.dp, bottom = 8.dp).height(with(LocalDensity.current) { 20.sp.toDp() }),
            Alignment.CenterStart,
        ) {
            Short(caption, 16)
        }
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
            for (plus in listOf(false, true)) {
                val change = { set((value + if (plus) step else -step).coerceIn(range.first, range.last)) }
                Tap(
                    change,
                    Modifier.weight(1f).heightIn(min = maxOf(50.dp, (60 * scale).dp)).border(2.dp, LocalInk.current),
                    says = "${if (plus) "Raise" else "Lower"} $caption, now $shown",
                    tag = "${if (plus) "plus" else "minus"} $caption",
                    align = Alignment.Center,
                ) {
                    val ink = LocalInk.current
                    Canvas(Modifier.size(20.dp)) {
                        drawLine(ink, Offset(0f, center.y), Offset(size.width, center.y), 3.5.dp.toPx())
                        if (plus) drawLine(ink, Offset(center.x, 0f), Offset(center.x, size.height), 3.5.dp.toPx())
                    }
                }
            }
        }
    }
}

/** The app's own number pad, so a loss is four taps and no keyboard slides over the page. */
@Composable
fun Keypad(digits: String, minus: Boolean = false, set: (String) -> Unit) {
    val scale = LocalScale.current
    val height = Modifier.heightIn(min = maxOf(48.dp, (62 * scale).dp))
    fun add(number: Int) {
        val sign = if (digits.startsWith("-")) "-" else ""
        val plain = digits.removePrefix("-").let { if (it == "0") "" else it }
        if (plain.length < 7) set("$sign$plain$number")
    }
    @Composable
    fun key(label: String, modifier: Modifier, says: String = label, onClick: () -> Unit) =
        Tap(onClick, modifier.then(height), says = says, tag = "key $label", align = Alignment.Center) {
            OneLine(label, (44 * maxOf(scale, 0.8f)).dp.fixed, tracking = 0f)
        }
    for (row in listOf(1..3, 4..6, 7..9)) Row(Modifier.fillMaxWidth()) {
        for (number in row) key("$number", Modifier.weight(1f)) { add(number) }
    }
    Row(Modifier.fillMaxWidth()) {
        if (minus)
            key("±", Modifier.weight(1f), "Below zero or above") {
                set(if (digits.startsWith("-")) digits.drop(1) else "-$digits")
            }
        else Box(Modifier.weight(1f))
        key("0", Modifier.weight(1f)) { add(0) }
        Tap({ set(digits.dropLast(1)) }, Modifier.weight(1f).then(height), says = "Delete", align = Alignment.Center) {
            val ink = LocalInk.current
            Canvas(Modifier.size(32.dp, 24.dp)) {
                val line = Stroke(3.dp.toPx())
                val edge =
                    Path().apply {
                        moveTo(size.width * 0.3f, 2f)
                        lineTo(size.width - 2f, 2f)
                        lineTo(size.width - 2f, size.height - 2f)
                        lineTo(size.width * 0.3f, size.height - 2f)
                        lineTo(2f, center.y)
                        close()
                    }
                drawPath(edge, ink, style = line)
                val x = size.width * 0.63f
                val arm = size.height * 0.2f
                drawLine(
                    ink,
                    Offset(x - arm, center.y - arm),
                    Offset(x + arm, center.y + arm),
                    line.width,
                    StrokeCap.Square,
                )
                drawLine(
                    ink,
                    Offset(x - arm, center.y + arm),
                    Offset(x + arm, center.y - arm),
                    line.width,
                    StrokeCap.Square,
                )
            }
        }
    }
}

/** One line to type on, on the panel. */
@Composable
fun Line(
    label: String,
    text: String,
    limit: Int = 90,
    number: Boolean = false,
    capitals: KeyboardCapitalization = KeyboardCapitalization.Sentences,
    focus: Boolean = true,
    next: Boolean = false,
    fill: Fill? = null,
    size: Int = 30,
    done: () -> Unit = {},
    set: (String) -> Unit,
) {
    val secret = fill == Fill.Password || fill == Fill.NewPassword
    val filled = if (fill == null) Modifier else LocalPlatform.current.fills(fill)
    val asks = remember { FocusRequester() }
    var field by remember { mutableStateOf(TextFieldValue(text, TextRange(text.length))) }
    if (field.text != text) field = TextFieldValue(text, TextRange(text.length))
    BasicTextField(
        field,
        { new ->
            val clean =
                if (number) new.text.filter { it in '0'..'9' }.take(7) else new.text.replace("\n", " ").take(limit)
            field = if (clean == new.text) new else TextFieldValue(clean, TextRange(clean.length))
            set(clean)
        },
        Modifier.fillMaxWidth().focusRequester(asks).then(filled).semantics { contentDescription = label },
        textStyle = style(size.dp.fixed, Bold),
        singleLine = true,
        cursorBrush = SolidColor(LocalSurface.current.mark),
        keyboardOptions =
            KeyboardOptions(
                if (number) KeyboardCapitalization.None else capitals,
                autoCorrect = !number && capitals == KeyboardCapitalization.Sentences,
                keyboardType =
                    if (number) KeyboardType.Number
                    else if (secret) KeyboardType.Password
                    else if (fill != null) KeyboardType.Email else KeyboardType.Text,
                imeAction = if (next) ImeAction.Next else ImeAction.Done,
            ),
        keyboardActions = KeyboardActions(onDone = { done() }),
        visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
        decorationBox = { typed ->
            Column {
                Box(Modifier.fillMaxWidth().heightIn(min = 56.dp), Alignment.CenterStart) {
                    if (text.isEmpty())
                        Ink(LocalInk.current.copy(alpha = FAINT)) { OneLine(label, size.dp.fixed, tracking = 0f) }
                    typed()
                }
                Box(Modifier.fillMaxWidth().height(2.dp).background(LocalInk.current))
            }
        },
    )
    if (focus) LaunchedEffect(Unit) { asks.requestFocus() }
}

/** Held down for [millis] without moving away. Letting go early only tells [holding]. */
@Composable
fun Modifier.held(millis: Long, holding: (Boolean) -> Unit, done: () -> Unit): Modifier {
    val finish by rememberUpdatedState(done)
    val tell by rememberUpdatedState(holding)
    return pointerInput(millis) {
        awaitEachGesture {
            awaitFirstDown()
            tell(true)
            var early = false
            try {
                withTimeout(millis) {
                    waitForUpOrCancellation()
                    early = true
                }
            } catch (_: androidx.compose.ui.input.pointer.PointerEventTimeoutCancellationException) {}
            tell(false)
            if (!early) finish()
        }
    }
}

/** Asked before anything is thrown away. */
@Composable
fun Sure(question: String, more: String? = null, no: () -> Unit, yes: () -> Unit) {
    OneLine(question, 30.dp.fixed)
    if (more != null) Label(more, 16, Modifier.padding(top = 6.dp))
    Main("Remove it", Modifier.padding(top = 14.dp), onClick = yes)
    Plain("Keep it", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = no)
}

package com.asheesh8.tradejournal.floor

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.TabBar
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.FAINT
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalInk
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.bottomSpace
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style
import kotlin.math.floor

/** The name of the page that everything was opened from. */
val LocalBase = compositionLocalOf { "Floor" }

/** The panel on the Floor. It grows or shrinks from where it was on the page before. */
@Composable
fun FloorTray(
    tabs: Boolean = true,
    /** Nothing but the tabs. */
    snug: Boolean = false,
    /** Its size changes at its own pace. */
    grows: Boolean = true,
    content: @Composable ColumnScope.() -> Unit = {},
) =
    On(LocalLook.current.onPanel) {
        val floor = LocalPit.current.floor
        val arrival = LocalArrival.current
        val surface = LocalSurface.current
        val still = LocalPlatform.current.still
        var top by remember { mutableStateOf<Float?>(null) }
        val above by animateDpAsState(if (snug) 0.dp else 12.dp, tween(if (still) 0 else 320, easing = Settle))
        Column(
            Modifier.fillMaxWidth()
                .onGloballyPositioned { at ->
                    at.positionInRoot().y.let {
                        top = it
                        if (arrival.stop?.leaving != true) floor.panel = it
                    }
                }
                .drawBehind {
                    val old = arrival.stop?.panel?.takeIf { it > 0 && !arrival.still }
                    val start = if (old == null) 0f else (old - (top ?: old)) * (1 - arrival.placed)
                    val shown = if (old == null) arrival.page else 1f
                    drawRect(surface.back, Offset(0f, start), Size(size.width, size.height - start), alpha = shown)
                    drawRect(surface.line, Offset(0f, start), Size(size.width, 1.dp.toPx()), alpha = shown)
                }
                // A tap on the panel is never a tap on what lies behind it.
                .pointerInput(Unit) {}
                .page()
                .padding(top = above, bottom = 4.dp + bottomSpace())
        ) {
            Column(
                Modifier.fillMaxWidth()
                    .settles(0.dp)
                    .then(if (grows && !still) Modifier.animateContentSize(tween(320, easing = Settle)) else Modifier),
                content = content,
            )
            if (tabs) TabBar()
        }
    }

/** A thin line between parts. */
@Composable
fun Hair(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(LocalLook.current.line))

/** Words as they were typed, on as many lines as they take. */
@Composable
fun Typed(
    text: String,
    size: Int,
    modifier: Modifier = Modifier,
    weight: FontWeight = Regular,
    lines: Int = Int.MAX_VALUE,
) =
    BasicText(
        text,
        modifier,
        style(size.sp, weight, if (weight == Regular) -0.005f else -0.01f).copy(lineHeight = 1.3.em),
        maxLines = lines,
        overflow = TextOverflow.Ellipsis,
    )

/** A box that fills from the bottom when it is on. */
@Composable
fun FillButton(
    label: String,
    on: Boolean,
    modifier: Modifier = Modifier,
    size: Int = 17,
    height: Dp = 44.dp,
    edge: Boolean = true,
    paper: Color = LocalSurface.current.back,
    /** For a box that is filled because it matters most, not because it is on. */
    chosen: Boolean = on,
    enabled: Boolean = true,
    /** Takes all the room it is given. */
    wide: Boolean = false,
    symbol: Symbol? = null,
    /** What is read aloud, when the label alone isn't enough. */
    says: String = label,
    action: () -> Unit,
) {
    val surface = LocalSurface.current
    val filled by animateFloatAsState(if (on) 1f else 0f, tween(if (LocalPlatform.current.still) 0 else 300))
    Tap(action, modifier, says = says, chosen = chosen, enabled = enabled, align = Alignment.Center) {
        @Composable
        fun face(ink: Color, isFilled: Boolean) =
            Box(Modifier.heightIn(min = height).padding(horizontal = 12.dp), Alignment.Center) {
                Ink(ink) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (symbol != null) Picture(symbol, 21.dp, isFilled)
                        if (label.isNotEmpty()) Short(label, size, weight = Bold)
                    }
                }
            }
        Box(
            (if (wide) Modifier.fillMaxWidth() else Modifier)
                .heightIn(min = height)
                .background(paper)
                .then(if (edge) Modifier.border(2.dp, surface.ink) else Modifier),
            Alignment.Center,
        ) {
            face(surface.ink, isFilled = false)
            Box(
                Modifier.matchParentSize().drawWithContent {
                    clipRect(top = this.size.height * (1 - filled)) {
                        drawRect(surface.ink)
                        this@drawWithContent.drawContent()
                    }
                },
                Alignment.Center,
            ) {
                face(paper, isFilled = true)
            }
        }
    }
}

/** Typing on the panel, as many lines as it takes. */
@Composable
fun Typing(
    label: String,
    text: String,
    limit: Int = 500,
    size: Int = 26,
    focus: Boolean = true,
    name: Boolean = false,
    modifier: Modifier = Modifier,
    set: (String) -> Unit,
) {
    val asks = remember { FocusRequester() }
    BasicTextField(
        text,
        { set(it.take(limit)) },
        modifier.fillMaxWidth().focusRequester(asks).semantics { contentDescription = label },
        textStyle = style(size.sp, Bold, -0.01f),
        maxLines = 4,
        singleLine = name,
        cursorBrush = SolidColor(LocalSurface.current.mark),
        keyboardOptions =
            KeyboardOptions(
                if (name) KeyboardCapitalization.None else KeyboardCapitalization.Sentences,
                autoCorrect = !name,
            ),
        decorationBox = { typed ->
            Column {
                Box(Modifier.fillMaxWidth().heightIn(min = 50.dp).padding(vertical = 6.dp), Alignment.CenterStart) {
                    if (text.isEmpty()) Ink(LocalInk.current.copy(alpha = FAINT)) { Short(label, size, weight = Bold) }
                    typed()
                }
                Box(Modifier.fillMaxWidth().height(2.dp).background(LocalInk.current))
            }
        },
    )
    if (focus) LaunchedEffect(Unit) { asks.requestFocus() }
}

/** Asked on the panel before something that can't be taken back. */
@Composable
fun Asked(question: String, more: String?, yes: String, no: () -> Unit, enabled: Boolean = true, action: () -> Unit) {
    OneLine(question, 26.dp.fixed)
    if (more != null) Label(more, 16, Modifier.padding(top = 6.dp))
    Button(yes, Modifier.padding(top = 14.dp), enabled = enabled, onClick = action)
    Plain("Never mind", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = no)
}

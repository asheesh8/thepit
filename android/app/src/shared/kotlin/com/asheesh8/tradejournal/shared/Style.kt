package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.LayoutModifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

val Regular = FontWeight.Normal
val Medium = FontWeight.Medium
val Bold = FontWeight.Bold

/** What the words being drawn are on. */
val LocalSurface = compositionLocalOf { Look.day.onPaper }
/** The color words and lines are drawn in. */
val LocalInk = compositionLocalOf { Look.day.ink }
/** Answers and numbers shrink a little on short phones, but never below a 48 dp target. */
val LocalScale = compositionLocalOf { 1f }
/** Width inside the page margins. */
val LocalWidth = compositionLocalOf { 327.dp }
/** The left margin. On a wide screen it grows, so the words stay in a column as wide as a phone. */
val LocalMargin = compositionLocalOf { 24.dp }

/** Words, lines and buttons inside take their colors from this surface. */
@Composable
fun On(surface: Surface, content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalSurface provides surface, LocalInk provides surface.ink, content = content)

@Composable
fun Ink(color: Color, content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalInk provides color, content = content)

/** The page margins. Words get a slightly narrower one on the right, as ragged lines look wider there. */
@Composable
fun Modifier.page(right: Dp = 24.dp) = padding(start = LocalMargin.current, end = LocalMargin.current - 24.dp + right)

/** A size that ignores the phone's text size setting, for words that already fill the page. */
val Dp.fixed: TextUnit
    @Composable get() = with(LocalDensity.current) { this@fixed.toSp() }

// "Animated" places letters at exact widths. Without it older and less sharp phones round each one, and the spaces
// close up.
@Composable
fun style(size: TextUnit, weight: FontWeight, tracking: Float = 0f, color: Color = LocalInk.current) =
    TextStyle(
        color = color,
        fontFamily = Familjen,
        fontWeight = weight,
        fontSize = size,
        letterSpacing = tracking.em,
        textMotion = TextMotion.Animated,
    )

/** Small labels, which grow with the phone's text size. */
@Composable
fun Label(
    text: String,
    size: Int,
    modifier: Modifier = Modifier,
    weight: FontWeight = Medium,
    lines: Int = Int.MAX_VALUE,
    align: TextAlign = TextAlign.Start,
) =
    BasicText(
        text,
        modifier,
        style(size.sp, weight).copy(textAlign = align, lineHeight = 1.2.em),
        maxLines = lines,
        overflow = TextOverflow.Ellipsis,
    )

/** One line that is drawn smaller when it doesn't fit, down to [smallest] of its size. */
@Composable
fun OneLine(
    text: String,
    size: TextUnit,
    modifier: Modifier = Modifier,
    weight: FontWeight = Bold,
    tracking: Float = -0.025f,
    smallest: Float = 0.6f,
) =
    BasicText(
        text,
        modifier.shrinks(smallest),
        style(size, weight, tracking),
        softWrap = false,
        maxLines = 1,
        overflow = TextOverflow.Visible,
    )

fun Modifier.shrinks(smallest: Float) = this then Shrinks(smallest)

private data class Shrinks(val smallest: Float) : LayoutModifier {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val placeable = measurable.measure(Constraints())
        val scale =
            if (constraints.hasBoundedWidth && placeable.width > constraints.maxWidth)
                (constraints.maxWidth.toFloat() / placeable.width).coerceAtLeast(smallest)
            else 1f
        val width = (placeable.width * scale).roundToInt().coerceIn(constraints.minWidth, constraints.maxWidth)
        val height = (placeable.height * scale).roundToInt().coerceIn(constraints.minHeight, constraints.maxHeight)
        return layout(width, height) {
            placeable.placeWithLayer(0, 0) {
                scaleX = scale
                scaleY = scale
                transformOrigin = TransformOrigin(0f, 0f)
            }
        }
    }

    // Asked how tall it is before it knows its width, it answers with a whole line.
    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int) =
        measurable.minIntrinsicHeight(Constraints.Infinity)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int) =
        measurable.maxIntrinsicHeight(Constraints.Infinity)
}

@Composable
fun Rule(modifier: Modifier = Modifier) =
    Box(modifier.fillMaxWidth().height(1.5.dp).background(LocalSurface.current.line))

@Composable fun Gap(height: Int) = Spacer(Modifier.height(height.dp))

/** Anything that can be tapped. It fades a little under the finger, and is never smaller than 48 dp. */
@Composable
fun Tap(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    says: String? = null,
    tag: String? = null,
    enabled: Boolean = true,
    chosen: Boolean? = null,
    align: Alignment = Alignment.CenterStart,
    touch: MutableInteractionSource = remember { MutableInteractionSource() },
    content: @Composable BoxScope.() -> Unit,
) {
    val pressed by touch.collectIsPressedAsState()
    var all = modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)
    if (tag != null) all = all.testTag(tag)
    Box(
        all.clickable(touch, null, enabled, role = Role.Button, onClick = onClick)
            .semantics { if (chosen != null) selected = chosen }
            // Said once, in place of whatever is drawn inside.
            .then(if (says != null) Modifier.clearAndSetSemantics { contentDescription = says } else Modifier)
            .alpha(if (pressed) 0.55f else 1f),
        align,
        content = content,
    )
}

/** One label on one line, drawn smaller when it doesn't fit. */
@Composable
fun Short(text: String, size: Int, modifier: Modifier = Modifier, weight: FontWeight = Medium) =
    OneLine(text, size.sp, modifier, weight, tracking = 0f, smallest = 0f)

/** A plain text button. */
@Composable
fun Plain(
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    align: Alignment = Alignment.CenterStart,
    onClick: () -> Unit,
) =
    Tap(onClick, modifier.heightIn(min = 50.dp), enabled = enabled, align = align) {
        OneLine(label, 20.sp, tracking = 0f, smallest = 0.7f)
    }

/** The line at the top of a page: where you are on the left, one way out on the right. */
@Composable
fun TopBar(left: String, onLeft: (() -> Unit)? = null, trailing: @Composable () -> Unit = {}) =
    Ink(LocalSurface.current.soft) {
        Row(Modifier.fillMaxWidth().page().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).padding(end = 12.dp)) {
                if (onLeft != null) Small(left, Alignment.CenterStart, onLeft) else Short(left, 15)
            }
            trailing()
        }
    }

@Composable
fun Small(label: String, align: Alignment = Alignment.CenterEnd, onClick: () -> Unit) =
    Tap(onClick, align = align) { Short(label, 15) }

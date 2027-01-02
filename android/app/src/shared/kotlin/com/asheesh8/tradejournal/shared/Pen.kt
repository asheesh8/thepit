package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.max

// Pictures of what the trader wrote down: the stop, the day, the account, the plan. None of them is there for its
// looks, so
// each is drawn from what is saved, and is left out when that isn't known. Each is read out as one sentence.

/**
 * Draws in dp, in the colors of what it stands on. Its words grow a little with the phone's text size, and the room for
 * them too.
 */
class Pen(
    private val scope: DrawScope,
    private val measurer: TextMeasurer,
    private val words: TextStyle,
    val grow: Float,
    val look: Look,
) {
    val width = scope.size.width / scope.density
    val height = scope.size.height / scope.density

    private fun Float.px() = this * scope.density

    fun line(
        x1: Float,
        y1: Float,
        x2: Float,
        y2: Float,
        color: Color = look.ink,
        wide: Float = 1f,
        dots: Boolean = false,
    ) =
        scope.drawLine(
            color,
            Offset(x1.px(), y1.px()),
            Offset(x2.px(), y2.px()),
            wide.px(),
            pathEffect = if (dots) PathEffect.dashPathEffect(floatArrayOf(3f.px(), 4f.px())) else null,
        )

    fun box(x: Float, y: Float, w: Float, h: Float, color: Color = look.ink) =
        scope.drawRect(color, Offset(x.px(), y.px()), Size(w.px(), h.px()))

    fun arrow(x: Float, y: Float, half: Float, tall: Float, color: Color = look.ink) =
        scope.drawPath(
            Path().apply {
                moveTo((x - half).px(), y.px())
                lineTo((x + half).px(), y.px())
                lineTo(x.px(), (y + tall).px())
                close()
            },
            color,
        )

    fun arc(center: Float, radius: Float, from: Float, sweep: Float, color: Color, wide: Float) =
        scope.drawArc(
            color,
            from,
            sweep,
            false,
            Offset((center - radius).px(), (center - radius).px()),
            Size(radius.px() * 2, radius.px() * 2),
            style = Stroke(wide.px()),
        )

    fun dot(x: Float, y: Float, radius: Float) = scope.drawCircle(look.ink, radius.px(), Offset(x.px(), y.px()))

    private fun laid(text: String, size: Float, weight: FontWeight, color: Color) =
        measurer.measure(
            text,
            words.copy(fontSize = with(scope) { (size * grow).dp.toSp() }, fontWeight = weight, color = color),
            softWrap = false,
            maxLines = 1,
        )

    fun measure(text: String, size: Float, weight: FontWeight = Medium) =
        laid(text, size, weight, look.ink).size.width / scope.density

    /**
     * [y] is the line the letters stand on, and [at] how much of the words is left of [x]. They never leave the
     * picture. Gives back where they begin and end.
     */
    fun say(
        x: Float,
        y: Float,
        text: String,
        size: Float = 12f,
        color: Color = look.soft,
        weight: FontWeight = Medium,
        at: Float = 0.5f,
        loose: Boolean = false,
    ): ClosedFloatingPointRange<Float> {
        val laid = laid(text, size, weight, color)
        val wide = laid.size.width / scope.density
        val left = (x - wide * at).let { if (loose) it else it.coerceIn(0f, max(0f, width - wide)) }
        scope.drawText(laid, topLeft = Offset(left.px(), y.px() - laid.firstBaseline))
        return left..(left + wide)
    }
}

@Composable
fun Drawn(
    height: Float,
    says: String,
    modifier: Modifier = Modifier,
    /** How much taller it is when words grow. */
    grows: Float = 0.5f,
    draw: Pen.() -> Unit,
) {
    val measurer = rememberTextMeasurer()
    val look = LocalLook.current
    val words = style(12.sp, Medium)
    val grow = LocalDensity.current.fontScale.coerceIn(1f, 1.35f)
    Canvas(
        modifier.fillMaxWidth().height((height * (1 + (grow - 1) * grows)).dp).semantics { contentDescription = says }
    ) {
        Pen(this, measurer, words, grow, look).draw()
    }
}

infix fun ClosedFloatingPointRange<Float>.hits(other: ClosedFloatingPointRange<Float>) =
    start < other.endInclusive + 6 && other.start < endInclusive + 6

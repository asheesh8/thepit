package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.glued
import com.asheesh8.tradejournal.rules.spoken
import kotlin.math.roundToInt

/**
 * Body copy in the app's two weights: thin words are the app's, bold words are the trader's. Lines sit closer than the
 * font's own line box, which is too open for sizes above 20.
 */
@Composable
fun Words(phrases: List<Phrase>, size: Int, modifier: Modifier = Modifier, heading: Boolean = false) {
    val scaled = grownSize(size)
    val mark = LocalSurface.current.mark
    val ink = LocalInk.current
    val words =
        remember(phrases, size, ink, mark) {
            phrases.flatMap { phrase ->
                (if (size > 44) phrase.text else phrase.text.glued)
                    .split(" ")
                    .filter { it.isNotEmpty() }
                    .map { Triple(it, phrase.bold, if (phrase.warns) mark else ink) }
            }
        }
    Layout(
        {
            for ((word, bold, color) in words) Ink(color) {
                OneLine(
                    word,
                    scaled.dp.fixed,
                    weight = if (bold) Bold else Regular,
                    tracking = if (scaled > 24) TRACKING else -0.01f,
                    smallest = 0.5f,
                )
            }
        },
        modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = phrases.spoken },
    ) { measurables, constraints ->
        val line = (scaled * 1.08f).dp.toPx()
        val space = (scaled * 0.2f).dp.toPx()
        var x = 0f
        var y = 0f
        val placed = measurables.map { measurable ->
            val word =
                measurable.measure(
                    constraints.copy(
                        minWidth = 0,
                        minHeight = 0,
                        maxHeight = androidx.compose.ui.unit.Constraints.Infinity,
                    )
                )
            if (x > 0 && x + word.width > constraints.maxWidth) {
                x = 0f
                y += line
            }
            Triple(word, x, y).also { x += word.width + space }
        }
        layout(constraints.maxWidth, (y + line).roundToInt().coerceIn(constraints.minHeight, constraints.maxHeight)) {
            for ((word, left, top) in placed) word.placeRelative(
                left.roundToInt(),
                (top + (line - word.height) / 2).roundToInt(),
            )
        }
    }
}

/**
 * One number, as large as [largest] or as the page is wide. Its height follows its size, so a long number leaves no
 * hole around it. The last digit is spaced normally, because tight spacing after it would cut its edge off.
 */
@Composable
fun Huge(
    text: String,
    largest: Int = 176,
    modifier: Modifier = Modifier,
    width: Dp = LocalWidth.current,
    says: String = text,
) {
    val ruler = rememberRuler()
    val size =
        minOf(
            largest.toFloat(),
            width.value / maxOf(ruler.measure(text.map { if (it.isDigit()) '0' else it }.joinToString(""), true), 0.1f),
        )
    val tight = buildAnnotatedString {
        withStyle(SpanStyle(letterSpacing = (-0.045f).em)) { append(text.dropLast(1)) }
        append(text.takeLast(1))
    }
    Box(modifier.height((size * 0.86f).dp).clearAndSetSemantics { contentDescription = says }, Alignment.CenterStart) {
        // The digits are about 0.7 of the size; the font's own box leaves a hole above and below.
        BasicText(
            tight,
            Modifier.wrapContentSize(Alignment.CenterStart, unbounded = true),
            style(size.dp.fixed, Bold).copy(fontFeatureSettings = "tnum"),
            softWrap = false,
            maxLines = 1,
            overflow = TextOverflow.Visible,
        )
    }
}

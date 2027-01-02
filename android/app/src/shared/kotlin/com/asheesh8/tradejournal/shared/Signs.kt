package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

@Composable
private fun Sign(
    width: Dp,
    height: Dp,
    modifier: Modifier = Modifier,
    line: Dp = 2.dp,
    draw: DrawScope.(Color, Stroke) -> Unit,
) {
    val ink = LocalInk.current
    Canvas(modifier.size(width, height)) { draw(ink, Stroke(line.toPx())) }
}

@Composable
fun Chevron(back: Boolean = false) =
    Ink(if (back) LocalInk.current else LocalSurface.current.soft) {
        Sign(10.dp, 16.dp) { ink, line ->
            val from = if (back) size.width * 0.85f else size.width * 0.15f
            val to = size.width - from
            drawPath(
                Path().apply {
                    moveTo(from, 1.5f)
                    lineTo(to, center.y)
                    lineTo(from, size.height - 1.5f)
                },
                ink,
                style = line,
            )
        }
    }

@Composable
fun Plus() =
    Sign(18.dp, 18.dp) { ink, line ->
        drawLine(ink, Offset(center.x, 0f), Offset(center.x, size.height), line.width)
        drawLine(ink, Offset(0f, center.y), Offset(size.width, center.y), line.width)
    }

@Composable
fun Check() =
    Sign(17.dp, 13.dp, line = 2.5.dp) { ink, line ->
        drawPath(
            Path().apply {
                moveTo(1f, size.height * 0.5f)
                lineTo(size.width * 0.35f, size.height - 2f)
                lineTo(size.width - 1f, 1f)
            },
            ink,
            style = line,
        )
    }

/** The red square means something is being left out. */
@Composable
fun FilterButton(isOn: Boolean, open: () -> Unit) {
    val mark = LocalSurface.current.mark
    Tap(open, says = if (isOn) "Show only, a filter is on" else "Show only", align = Alignment.Center) {
        Box(Modifier.newsMark(isOn, mark)) { Picture(Symbol.Filter) }
    }
}

/** A small red square at the top right corner: there is something here that isn't seen yet, or is being left out. */
fun Modifier.newsMark(isShown: Boolean, mark: Color) = drawBehind {
    if (isShown) drawRect(mark, Offset(size.width - 1.dp.toPx(), -2.dp.toPx()), Size(7.dp.toPx(), 7.dp.toPx()))
}

/** There is more to choose from under it. */
@Composable
private fun Down() =
    Sign(9.dp, 6.dp, line = 1.6.dp) { ink, line ->
        drawPath(
            Path().apply {
                moveTo(1f, 1f)
                lineTo(center.x, size.height - 1.5f)
                lineTo(size.width - 1f, 1f)
            },
            ink,
            style = line,
        )
    }

@Composable
private fun Sliders() =
    Sign(24.dp, 24.dp) { ink, line ->
        for ((y, x) in listOf(6f to 15f, 12f to 9f, 18f to 15f)) {
            drawLine(ink, Offset(3.dp.toPx(), y.dp.toPx()), Offset(21.dp.toPx(), y.dp.toPx()), line.width)
            drawLine(ink, Offset(x.dp.toPx(), (y - 3).dp.toPx()), Offset(x.dp.toPx(), (y + 3).dp.toPx()), line.width)
        }
    }

@Composable
fun SettingsButton(open: () -> Unit) =
    Tap(open, says = "Settings", align = Alignment.CenterEnd) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Sliders()
            Short("Settings", 17, weight = Bold)
        }
    }

@Composable
fun MoreButton(open: () -> Unit, says: String = "More") = Tap(open, says = says, align = Alignment.CenterEnd) { Dots() }

@Composable
private fun Dots() =
    Sign(20.dp, 4.dp) { ink, _ ->
        for (i in 0..2) drawRect(ink, Offset(i * 8.dp.toPx(), 0f), Size(4.dp.toPx(), 4.dp.toPx()))
    }

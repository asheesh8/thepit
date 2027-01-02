package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.shared.Drawn
import com.asheesh8.tradejournal.shared.LocalLook

/** How many dollars apart the ruler's marks are, and after how many of them a tall one comes. */
private class RulerMarks(val step: Int, val tallEvery: Int)

private val rulerMarks =
    listOf(
        RulerMarks(5, 5),
        RulerMarks(10, 5),
        RulerMarks(25, 4),
        RulerMarks(50, 4),
        RulerMarks(100, 5),
        RulerMarks(250, 4),
        RulerMarks(500, 4),
        RulerMarks(1000, 5),
    )
private const val MOST_MARKS = 16

/** The day's stop as a ruler without numbers. What is gone is red, and an arrow stands at what is left. */
@Composable
fun StopRuler(stop: Int, left: Int, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    Drawn(30f, "${left.dollars} left of my ${stop.dollars} stop.", modifier, grows = 0f) {
        val marks = rulerMarks.firstOrNull { stop / it.step <= MOST_MARKS } ?: RulerMarks(stop / MOST_MARKS, 4)
        val top = 11f
        fun place(dollars: Int) = 1 + (width - 2) * dollars / stop
        fun mark(dollars: Int, tall: Boolean) {
            val color = if (dollars > left) look.mark else look.ink
            line(place(dollars), top, place(dollars), top + if (tall) 14 else 8, color, if (tall) 1.6f else 1f)
        }
        for (i in 0..(stop - 1) / marks.step) mark(i * marks.step, tall = i % marks.tallEvery == 0)
        mark(stop, tall = true)
        if (left < stop) arrow(place(left), 0f, 5f, 8f)
    }
}

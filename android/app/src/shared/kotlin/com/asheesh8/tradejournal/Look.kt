package com.asheesh8.tradejournal

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color

/**
 * Every color in the app, named after what it is for. The names are the same as in the iPhone app's Colors.swift, so one
 * choice goes into both. Pages never use a color itself. For now the names hold the red and white the app already has.
 * Android reads two colors before the app has started, and those are in res/values/styles.xml.
 */
object Look {
    private val red = Color(0xFFC92A37)
    private val white = Color.White

    /** The page, and the words on it. */
    val paper = white
    val ink = red
    /** Dates, hints and anything that can wait. */
    val soft = red
    /** Lines between things on the page. */
    val line = red

    /** The panel at the bottom, and the words on it. */
    val panel = red
    val panelInk = white
    val panelLine = white.copy(alpha = 0.45f)
    /** The line under the tab that is open, and the cursor. */
    val panelMark = white

    /** The main button on the panel, and its label. */
    val button = white
    val buttonInk = red
    /** A small button on the page that is switched on, such as props. */
    val on = red
    val onInk = white

    /** My own chat messages. */
    val said = red
    val saidInk = white

    /** The one color that means something: the blank being filled in, a limit, signing. */
    val mark = red
    /** A trade outside the plan, or a day a limit was broken: behind it, its words, and the words that say so. */
    val broke = red
    val brokeInk = white
    val brokeMark = white

    /** Words that stand in for what will be typed, and the choice that isn't taken. */
    const val FAINT = 0.8f

    // What words are written on, put together from the names above.

    val onPaper = Surface(paper, ink, soft = soft, line = line, mark = mark, button = on, buttonInk = onInk)
    val onPanel = Surface(panel, panelInk, faintLine = panelLine, mark = panelMark, button = button, buttonInk = buttonInk)
    /** A page that is all one color, because a limit is reached or it has been signed, and what fills an account as its room runs out. */
    val onMark = Surface(mark, brokeInk)
    /** One row or half a page. */
    val onBroke = Surface(broke, brokeInk, mark = brokeMark)
}

/** Something words are written on, and every color used on it. */
@Immutable
class Surface(
    val back: Color,
    val ink: Color,
    val soft: Color = ink,
    val line: Color = ink,
    val faintLine: Color = line.copy(alpha = 0.45f),
    /** What stands out: the blank, the cursor, the open tab, the words that say a limit broke. */
    val mark: Color = ink,
    val button: Color = ink,
    val buttonInk: Color = back,
)

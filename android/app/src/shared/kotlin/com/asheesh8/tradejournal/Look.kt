package com.asheesh8.tradejournal

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color

/** Something words are written on. */
@Immutable
class Surface(
    val back: Color,
    val ink: Color,
    /** The one button the page is waiting for, and the words on it. */
    val button: Color = ink,
    val buttonInk: Color = back,
)

/**
 * Every color in the app, named after what it is for. Screens only use these names, so a new look is made here.
 * Two things Android reads before the app has started are in res/values/styles.xml: the color behind the first screen, and the accent.
 */
object Look {
    private val red = Color(0xFFC92A37)
    private val white = Color.White

    /** Where the words are. */
    val page = Surface(back = white, ink = red)
    /** The bottom of every page: the answers and the four tabs. */
    val panel = Surface(back = red, ink = white)
    /** What rises over the page while signing, and the page once it is signed. */
    val signed = Surface(back = red, ink = white)
    /** The whole page when a limit is reached, and while walking away. */
    val stopped = Surface(back = red, ink = white)
    /** One row to look at: a trade outside the plan, a day a limit broke, and what was done that day. */
    val marked = Surface(back = red, ink = white)
    /** What rises in an account as its room runs out. */
    val used = Surface(back = red, ink = white)
    /** Something that still has to be done: a week to finish, or a phone that is too full to save. */
    val notice = Surface(back = red, ink = white)

    /** Lines between things that belong together, and words that stand in for what will be typed. */
    const val FAINT_LINE = 0.45f
    const val FAINT_WORDS = 0.8f
}

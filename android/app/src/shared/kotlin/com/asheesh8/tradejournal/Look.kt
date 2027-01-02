package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Instrument
import com.asheesh8.tradejournal.rules.said

/**
 * Every color in the app, named for what it is for. The names and values are the same as in the iPhone app's
 * Colors.swift, so one choice goes into both. Pages use these names and never a color itself. Android reads the page's
 * color before the app has started, and that one is also in res/values/colors.xml and res/values-night/colors.xml.
 *
 * No words ever sit on red. Red is for small marks that mean something, and for the few words that are a warning.
 */
@Immutable
class Look(
    /** The page, and the words on it. */
    val paper: Color,
    val ink: Color,
    /** Dates, hints and anything that can wait. */
    val soft: Color,
    /** Lines between things on the page. */
    val line: Color,

    /** A block that stands on the page, such as one post in the feed. Its words are ink, its edge is line. */
    val card: Color,
    /** What a run of cards stands on, a shade off the page so their edges show. */
    val ground: Color,

    /** The panel at the bottom, and the words on it. */
    val panel: Color,
    val panelInk: Color,
    val panelLine: Color,
    /** The square by a tab with something new, and the cursor. */
    val panelMark: Color,

    /** The main button on the panel, and its label. */
    val button: Color,
    val buttonInk: Color,
    /** A small button on the page that is switched on, such as props. */
    val on: Color,
    val onInk: Color,

    /** My own chat messages. */
    val said: Color,
    val saidInk: Color,

    /** The one color that means something: the blank being filled in, a limit, signing. */
    val mark: Color,

    /** The small square that says which market a trade was on. These are the only other colors. */
    val markets: Map<Instrument, Color>,
    /** A thin edge around that square, which only the night needs. */
    val tileEdge: Color,
) {
    // What words are written on, put together from the names above.

    val onPaper = Surface(paper, ink, soft, line, mark, on, onInk)
    val onCard = Surface(card, ink, soft, line, mark, on, onInk)
    val onPanel = Surface(panel, panelInk, panelInk, panelLine, panelMark, button, buttonInk)

    companion object {
        val day =
            Look(
                paper = Color(0xFFF5F5F4),
                ink = Color(0xFF1B1C1E),
                soft = Color(0xFF5F6266),
                line = Color(0xFFD3D4D6),
                card = Color(0xFFFFFFFF),
                ground = Color(0xFFE9EAEA),
                panel = Color(0xFFE5E6E7),
                panelInk = Color(0xFF1B1C1E),
                panelLine = Color(0xFFC6C8CA),
                panelMark = Color(0xFFC92A37),
                button = Color(0xFF1B1C1E),
                buttonInk = Color(0xFFF5F5F4),
                on = Color(0xFF1B1C1E),
                onInk = Color(0xFFF5F5F4),
                said = Color(0xFF1B1C1E),
                saidInk = Color(0xFFF5F5F4),
                mark = Color(0xFFC92A37),
                markets =
                    mapOf(
                        Instrument.Nasdaq to Color(0xFF2D6D7A),
                        Instrument.SAndP to Color(0xFF456697),
                        Instrument.Dow to Color(0xFF6F635C),
                        Instrument.Russell to Color(0xFF745A92),
                        Instrument.Gold to Color(0xFF7D6208),
                        Instrument.Silver to Color(0xFF5F656C),
                        Instrument.Oil to Color(0xFF373C44),
                        Instrument.Gas to Color(0xFF8D5A2D),
                    ),
                tileEdge = Color.Transparent,
            )

        /** For a phone that is set to dark. */
        val night =
            Look(
                paper = Color(0xFF17181A),
                ink = Color(0xFFDEDEDB),
                soft = Color(0xFF9A9DA1),
                line = Color(0xFF34363A),
                card = Color(0xFF202225),
                ground = Color(0xFF111214),
                panel = Color(0xFF232528),
                panelInk = Color(0xFFDEDEDB),
                panelLine = Color(0xFF3D4044),
                panelMark = Color(0xFFEE6068),
                button = Color(0xFFDEDEDB),
                buttonInk = Color(0xFF17181A),
                on = Color(0xFFDEDEDB),
                onInk = Color(0xFF17181A),
                said = Color(0xFF3A3E43),
                saidInk = Color(0xFFDEDEDB),
                mark = Color(0xFFEE6068),
                markets =
                    mapOf(
                        Instrument.Nasdaq to Color(0xFF337B8A),
                        Instrument.SAndP to Color(0xFF4E73AA),
                        Instrument.Dow to Color(0xFF7D7068),
                        Instrument.Russell to Color(0xFF8166A1),
                        Instrument.Gold to Color(0xFF8A6D0A),
                        Instrument.Silver to Color(0xFF6C7379),
                        Instrument.Oil to Color(0xFF4C535C),
                        Instrument.Gas to Color(0xFF9E6532),
                    ),
                tileEdge = Color(0x40FFFFFF),
            )
    }
}

/** The colors in use, by day or by night. */
val LocalLook = staticCompositionLocalOf { Look.day }

/** Something words are written on, and every color used on it. */
@Immutable
class Surface(
    val back: Color,
    val ink: Color,
    val soft: Color,
    val line: Color,
    /** What stands out: the blank, the cursor, the open tab, the words that are a warning. */
    val mark: Color,
    val button: Color,
    val buttonInk: Color,
)

/** Words that stand in for what will be typed. */
const val FAINT = 0.72f

/**
 * Something to look at twice: a trade outside the plan, or a day a limit was broken. A red bar stands at its left edge.
 */
@Composable
fun Modifier.marked(on: Boolean): Modifier {
    val mark = LocalLook.current.mark
    return if (!on) this
    else
        drawWithContent {
            drawContent()
            drawRect(mark, size = Size(6.dp.toPx(), size.height))
        }
}

/**
 * A red line over a quiet one, this much of the way across: how far a signature is, or how much of an account's room is
 * gone.
 */
@Composable
fun Filling(track: Color, modifier: Modifier = Modifier, amount: () -> Float) {
    val mark = LocalLook.current.mark
    Box(
        modifier.fillMaxWidth().height(6.dp).background(track).drawWithContent {
            drawRect(mark, size = Size(size.width * amount().coerceIn(0f, 1f), size.height))
        }
    )
}

package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Instrument
import com.asheesh8.tradejournal.rules.PropAccount

/** A symbol in the color of the words around it. It is never read aloud, because words stand beside it. */
@Composable
fun Picture(symbol: Symbol, size: Dp = 24.dp, isFilled: Boolean = false, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val path =
        remember(symbol, isFilled) {
            PathParser().parsePathString(if (isFilled) symbol.filled else symbol.outline).toPath()
        }
    Canvas(modifier.size(size)) {
        scale(this.size.width / symbol.side, pivot = Offset.Zero) {
            translate(top = -symbol.top) { drawPath(path, ink) }
        }
    }
}

private val tileSize = 34.dp

/** The market a trade was on, as a small square. Its name is always beside it, so the square itself is silent. */
@Composable
fun MarketTile(market: String, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    val instrument = Instrument.of(market)
    val back = if (instrument == null) look.button else look.markets.getValue(instrument)
    Box(
        modifier.size(tileSize).background(back).border(1.dp, look.tileEdge).clearAndSetSemantics {},
        Alignment.Center,
    ) {
        Ink(if (instrument == null) look.buttonInk else Color.White) {
            when (instrument) {
                Instrument.Nasdaq -> TileWord("100")
                Instrument.SAndP -> TileWord("500")
                Instrument.Dow -> TileWord("30")
                Instrument.Russell -> TileWord("2K")
                Instrument.Gold -> Picture(Symbol.GoldBars, 20.dp)
                Instrument.Silver -> Picture(Symbol.Coins, 20.dp)
                Instrument.Oil -> Picture(Symbol.Drop, 20.dp)
                Instrument.Gas -> Picture(Symbol.Flame, 20.dp)
                null -> TileWord(market.trim().take(2).uppercase())
            }
        }
    }
}

/**
 * An account's size, outlined. It stands where a firm's logo would, because no firm has said yes to that yet. An
 * account whose size isn't known gets none.
 */
@Composable
fun SizeTile(account: PropAccount) {
    val size = account.sizeInThousands ?: return
    Box(
        Modifier.size(tileSize).border(1.dp, LocalSurface.current.ink).clearAndSetSemantics {},
        Alignment.Center,
    ) {
        TileWord("${size}K")
    }
}

/** The letters keep their size, because the square does too. */
@Composable
private fun TileWord(word: String) =
    OneLine(word, (if (word.length > 3) 11 else 13).dp.fixed, tracking = 0f, smallest = 0.5f)

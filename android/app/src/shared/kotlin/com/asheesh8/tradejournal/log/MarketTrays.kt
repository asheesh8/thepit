package com.asheesh8.tradejournal.log

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.checkin.Choice
import com.asheesh8.tradejournal.rules.Instrument
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.MarketTile
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Pairs
import com.asheesh8.tradejournal.shared.Rule
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.fixed

@Composable
internal fun SideAndMarketTray(pages: LogPages) {
    val pit = LocalPit.current
    Tray("Which way, and on what?") {
        Row(Modifier.fillMaxWidth()) {
            for (option in Side.entries) SideAnswer(option, pages.at.side == option, Modifier.weight(1f)) {
                pages.at = pages.at.copy(side = option)
            }
        }
        Rule(Modifier.padding(top = 6.dp))
        Pairs(usualMarkets(pit) + "Other") { name, modifier ->
            if (name == "Other") Answer(name, 40, 62, modifier) { pages.at = pages.at.copy(choosing = Choosing.Other) }
            else MarketAnswer(name, modifier) { pages.chooseMarket(name) }
        }
        pit.ledger.account(pages.at.account)?.let {
            Choice("On ${it.name}") { pages.at = pages.at.copy(choosing = Choosing.Account) }
        }
    }
}

/** Long or short. The chosen one is underlined. */
@Composable
private fun SideAnswer(side: Side, isChosen: Boolean, modifier: Modifier, choose: () -> Unit) =
    Tap(choose, modifier.heightIn(min = 66.dp), chosen = isChosen) {
        val line = if (isChosen) LocalSurface.current.mark else Color.Transparent
        Column(Modifier.width(IntrinsicSize.Max).alpha(if (isChosen) 1f else 0.8f)) {
            OneLine(side.label, 44.dp.fixed)
            Box(Modifier.fillMaxWidth().height(5.dp).background(line))
        }
    }

@Composable
internal fun OtherMarketTray(pages: LogPages) {
    val others = Instrument.entries.map { it.micro } - usualMarkets(LocalPit.current).toSet()
    Tray("Which market?") {
        Many(362) {
            for (market in others) NamedMarket(market) { pages.chooseMarket(market) }
            Answer("Another one", 30, 58) { pages.at = pages.at.copy(choosing = Choosing.Typed) }
        }
    }
}

@Composable
internal fun TypedMarketTray(pages: LogPages) =
    Tray("Which market?") {
        val typed = pages.at.typed
        Line(
            "Symbol",
            typed,
            8,
            capitals = KeyboardCapitalization.Characters,
            done = pages::useTypedMarket,
        ) {
            pages.at = pages.at.copy(typed = it)
        }
        Main(
            "Use ${typed.trim().uppercase().ifEmpty { "it" }}",
            Modifier.padding(vertical = 12.dp),
            typed.isNotBlank(),
            pages::useTypedMarket,
        )
    }

/** The five markets most likely to be the answer: the ones they traded last, then the ones most people trade. */
private fun usualMarkets(pit: Pit): List<String> {
    val traded = pit.ledger.book.trades.reversed().map { it.market }.filter { it.isNotEmpty() }
    return (traded + Trade.markets).distinct().take(5)
}

/** One of two side by side, in large letters. */
@Composable
fun MarketAnswer(market: String, modifier: Modifier, choose: () -> Unit) {
    val line = LocalSurface.current.line
    val height = (62 * LocalScale.current).dp.coerceAtLeast(48.dp)
    Tap(choose, modifier.fillMaxWidth().heightIn(min = height).underlined(line), says = market) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            MarketTile(market)
            OneLine(market, 36.dp.fixed)
        }
    }
}

/** A market by its name, for those who don't know every symbol. */
@Composable
private fun NamedMarket(market: String, choose: () -> Unit) {
    val name = Instrument.nameOf(market).orEmpty()
    val surface = LocalSurface.current
    Tap(choose, Modifier.fillMaxWidth().heightIn(min = 58.dp).underlined(surface.line), says = "$name, $market") {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            MarketTile(market)
            Column {
                Short(name, 20, weight = Bold)
                Short(market, 15)
            }
        }
    }
}

private fun Modifier.underlined(line: Color) = drawBehind {
    drawRect(line, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx()))
}

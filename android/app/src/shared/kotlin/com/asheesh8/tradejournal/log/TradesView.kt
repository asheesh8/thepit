package com.asheesh8.tradejournal.log

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.liesUnderCallPicture
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.data.sync.Website
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.review.JournalParts
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.FilterButton
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.MarketTile
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.stacked
import java.time.Duration

/**
 * Every trade, newest first, in a block for each day. A trade that stuck to the plan needs no words, so only the others
 * say why.
 */
@Composable
fun TradesView() {
    val pit = LocalPit.current
    val filter = pit.tradeFilter
    LocalPlatform.current.Back(filter.isOn) { pit.tradeFilter = TradeFilter() }
    Screen(
        top = {
            TitleBar("Journal") {
                if (pit.ledger.book.trades.isNotEmpty()) FilterButton(filter.isOn) { pit.open(Page.ShowOnly) }
            }
            JournalParts()
        },
        panel = { Go("Log a trade") { pit.page = Page.Logging(null) } },
    ) {
        TradeList(filter)
    }
}

@Composable
private fun TradeList(filter: TradeFilter) {
    val pit = LocalPit.current
    val all = pit.ledger.book.trades
    val shown = all.filter(filter::shows)
    val byDay = shown.groupBy { it.day }
    // Trades written on the website don't know their plan, session or account, so no filter can take them.
    val fromWebsite = if (filter.isOn) emptyList() else pit.sync.website.trades(besides = all)
    val websiteByDay = fromWebsite.groupBy { it.day }
    val days = (byDay.keys + websiteByDay.keys).sortedDescending()
    if (days.isEmpty() && !filter.isOn) return NothingLogged()
    LazyColumn(
        Modifier.fillMaxSize().background(LocalLook.current.ground).liesUnderCallPicture(),
        contentPadding =
            PaddingValues(start = blockEdge, end = blockEdge, top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        if (filter.isOn) item(key = "filter") { FilterIsOn(shown, all.size) }
        for (day in days) {
            item(key = "day ${day.key}") { DayName(day) }
            item(key = "trades ${day.key}") { DayTrades(byDay[day].orEmpty().reversed(), websiteByDay[day].orEmpty()) }
        }
    }
}

@Composable
private fun NothingLogged() = Ground {
    Block {
        Ink(LocalSurface.current.soft) { TradeLine("MNQ", "Short MNQ", "", "−$50", off = false, says = null) }
        Hair()
        val words =
            listOf(mine("Nothing logged yet."), app("Each trade gets a row like this one. It takes about ten seconds."))
        Words(words, 18, Modifier.padding(14.dp))
    }
}

/** What the filter found. A tap turns it off. */
@Composable
private fun FilterIsOn(shown: List<Trade>, all: Int) {
    val pit = LocalPit.current
    Block(Modifier.padding(bottom = 6.dp)) {
        val found = "${shown.size} of ${all.of("trade")}, ${shown.net.signedDollars}"
        Tap(
            { pit.tradeFilter = TradeFilter() },
            Modifier.fillMaxWidth().heightIn(min = 52.dp),
            says = "$found. Show every trade",
        ) {
            Row(
                Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                Arrangement.spacedBy(10.dp),
                Alignment.CenterVertically,
            ) {
                Label(found, 18, Modifier.weight(1f), weight = Bold)
                Label("Show all", 16, weight = Bold)
            }
        }
    }
}

@Composable
private fun DayTrades(trades: List<Trade>, fromWebsite: List<Website.Entry>) =
    Block(Modifier.padding(bottom = 6.dp)) {
        // A filter changes how many rows there are, so each goes by its own name.
        trades.forEachIndexed { i, trade ->
            key(trade.id) {
                if (i > 0) Hair()
                TradeRow(trade)
            }
        }
        fromWebsite.forEachIndexed { i, entry ->
            key(entry.id) {
                if (i > 0 || trades.isNotEmpty()) Hair()
                WebsiteRow(entry)
            }
        }
    }

/** A day's name, and that it broke a limit if it did. */
@Composable
private fun DayName(day: TradingDay) {
    val pit = LocalPit.current
    val closing = pit.ledger.closing(day)
    val brokeLimits = closing != null && !closing.keptLimits
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 2.dp).semantics(mergeDescendants = true) { heading() },
        Arrangement.spacedBy(10.dp),
        Alignment.CenterVertically,
    ) {
        Ink(LocalSurface.current.soft) {
            Box(Modifier.weight(1f)) { Short(nameInList(day, pit.day), 15, weight = Bold) }
            if (brokeLimits && !pit.tradeFilter.isOn) Short("Broke my limits", 15, weight = Bold)
        }
    }
}

/** "Today", "Thursday", and with its date once a weekday alone could mean two days. */
private fun nameInList(day: TradingDay, today: TradingDay): String {
    val daysAgo = Duration.between(day.middle, today.middle).toDays()
    return if (day == today) "Today" else if (daysAgo < 7) day.name else "${day.name}, ${day.short}"
}

@Composable
fun TradeRow(trade: Trade, showsDay: Boolean = false) {
    val pit = LocalPit.current
    val why = trade.tag?.reason?.replaceFirstChar(Char::uppercase) ?: "Not in my plan"
    // Only a trade that broke the plan says so. The page of one trade, and a screen reader, always say which.
    val about = listOfNotNull(why.takeIf { !trade.inPlan }, trade.day.short.takeIf { showsDay }).joinToString(", ")
    val says = trade.sentence.spoken
    TradeLine(trade.market, trade.what, about, trade.result.signedDollars, off = !trade.inPlan, says = says) {
        pit.open(Page.OneTrade(trade.id))
    }
}

/** "Short MNQ" */
val Trade.what
    get() = "${side.label.replaceFirstChar(Char::uppercase)} $market"

@Composable
private fun WebsiteRow(entry: Website.Entry) {
    val pit = LocalPit.current
    val says = "${entry.amount}. ${entry.what} From the website."
    TradeLine(entry.symbol, entry.what.unended, "On the website", entry.amount, off = false, says = says) {
        pit.open(Page.WebsiteTrade(entry.id))
    }
}

/** One trade in a list: its market, which way with a word or two under it, and the result at the right. */
@Composable
private fun TradeLine(
    market: String,
    what: String,
    about: String,
    result: String,
    off: Boolean,
    says: String?,
    open: (() -> Unit)? = null,
) {
    val face: @Composable BoxScope.() -> Unit = {
        TradeFace(market, what, about, result, off, Modifier.padding(horizontal = 14.dp, vertical = 9.dp))
    }
    val wide = Modifier.fillMaxWidth().heightIn(min = 58.dp)
    if (open != null) Tap(open, wide, says = says, content = face)
    else Box(wide.semantics(mergeDescendants = true) {}, Alignment.CenterStart, content = face)
}

/** What a trade looks like wherever it is listed: in the journal and on the Floor. */
@Composable
fun TradeFace(
    market: String,
    what: String,
    about: String,
    result: String,
    off: Boolean,
    modifier: Modifier = Modifier,
) {
    val surface = LocalSurface.current
    val side = if (stacked) Alignment.Top else Alignment.CenterVertically
    Row(modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), side) {
        MarketTile(market, Modifier.padding(top = if (stacked) 4.dp else 0.dp))
        Column(Modifier.weight(1f)) {
            Short(what, 18, weight = Bold)
            if (about.isNotEmpty()) Ink(if (off) surface.mark else surface.soft) { Label(about, 15) }
            if (stacked) Short(result, 20, weight = Bold)
        }
        if (!stacked) Short(result, 19, weight = Bold)
    }
}

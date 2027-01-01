package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Website
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine

/** A trade written on the website, in the log. Thin where the trades logged here are bold, because it doesn't count toward the day's stop. */
@Composable
fun WebsiteRow(entry: Website.Entry, open: () -> Unit) = Tap(open, Modifier.fillMaxWidth(), says = "${entry.amount}. ${entry.what} From the website.") {
    Column(Modifier.page()) {
        Rule()
        Row(Modifier.padding(top = 9.dp, bottom = 13.dp), Arrangement.spacedBy(14.dp)) {
            Box(Modifier.width(124.dp).height(38.dp), Alignment.CenterStart) { OneLine(entry.amount, 36.dp.fixed, weight = Regular, tracking = -0.045f, smallest = 0.5f) }
            Column(Modifier.weight(1f).padding(top = 8.dp), Arrangement.spacedBy(2.dp)) {
                Words(listOf(app(entry.what), app("From the website.")), 19)
                if (entry.reflection.isNotEmpty()) Label(entry.reflection, 15, lines = 2)
            }
        }
    }
}

/** Read here, changed there. */
@Composable
fun WebsiteTradeView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val entry = pit.sync.website.trades(besides = pit.ledger.book.trades).firstOrNull { it.id == id }
    if (entry == null) { LaunchedEffect(Unit) { pit.page = Page.Tabs }; return }
    platform.Back(true) { pit.page = Page.Tabs }
    Screen({ TopBar("${entry.day.name}, ${platform.time(entry.at)}") { Small("Done") { pit.page = Page.Tabs } } }) {
        Scrolling {
            Words(listOf(mine(entry.amount + if (entry.result == null) "." else ""), app(entry.what)), 50)
            if (entry.reflection.isNotEmpty()) { Rule(); Words(listOf(app(entry.reflection)), 24) }
            Label("Written on the website, so it’s changed there. It doesn’t count toward my stop or my patterns here.", 16)
        }
    }
}

/** The rules pinned on the website. */
@Composable
fun PinnedView() = Page("My rules", Page.Settings) {
    Scrolling(18) {
        for (rule in LocalPit.current.sync.website.rules) { Rule(); Words(listOf(mine(rule.body)), 32) }
        Rule()
        Label("Pinned on the website, and changed there.", 16)
    }
}

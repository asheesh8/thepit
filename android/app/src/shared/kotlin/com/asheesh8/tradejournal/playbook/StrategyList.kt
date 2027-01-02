package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.review.JournalParts
import com.asheesh8.tradejournal.rules.Score
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.MarketTile
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar

/** Strategies, under Journal: one line for each, the last one used first. */
@Composable
fun StrategyList() {
    val pit = LocalPit.current
    val strategies = pit.playbook.listByLastUse(pit.store.signed)
    Screen(
        top = {
            TitleBar("Journal")
            JournalParts()
        },
        panel = { Go("Write a strategy") { pit.open(Page.WriteStrategy) } },
    ) {
        Ground {
            if (strategies.isEmpty())
                Explained(
                    "No strategies yet",
                    "Write down what you wait for, where you get in and where you’re wrong. " +
                        "Then it’s there to pick when you check in.",
                )
            else
                Block {
                    strategies.forEachIndexed { i, strategy ->
                        if (i > 0) Hair()
                        StrategyRow(strategy)
                    }
                }
            if (pit.sync.isOn)
                Block {
                    Detail("See what others trade", first = true) {
                        pit.open(Page.SharedStrategies)
                    }
                }
        }
    }
}

@Composable
private fun StrategyRow(strategy: Strategy) {
    val pit = LocalPit.current
    val trades = pit.ledger.book.trades.filter { it.strategy == strategy.id }
    val score = Score.ofTrades(trades)
    val record = if (trades.isEmpty()) "Not traded yet" else "${score.won} of ${score.all} made money"
    val markets = trades.map { it.market } + pit.playbook.listTests(strategy.id).map { it.market }
    val market = strategy.findOnlyMarket(markets)
    val open = { pit.open(Page.OneStrategy(strategy.id)) }
    Tap(open, Modifier.fillMaxWidth().heightIn(min = 68.dp), says = "${strategy.name}, $record") {
        Row(
            Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
            Arrangement.spacedBy(12.dp),
            Alignment.CenterVertically,
        ) {
            if (market != null) MarketTile(market)
            Column(Modifier.weight(1f)) {
                Label(strategy.name, 19, weight = Bold, lines = 2)
                Ink(LocalSurface.current.soft) { Label(record, 15) }
            }
            Chevron()
        }
    }
}

/** Plain words in a block, for a page with nothing on it yet. */
@Composable
fun Explained(title: String, text: String) = Block {
    Column(
        Modifier.padding(14.dp).semantics(mergeDescendants = true) {},
        Arrangement.spacedBy(5.dp),
    ) {
        Label(title, 20, weight = Bold)
        Typed(text, 18)
    }
}

/** Something worth knowing about the block above it. */
@Composable
fun SideNote(text: String) = Ink(LocalSurface.current.soft) { Label(text, 15, Modifier.padding(horizontal = 2.dp)) }

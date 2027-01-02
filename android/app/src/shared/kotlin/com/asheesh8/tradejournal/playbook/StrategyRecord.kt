package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.log.TradeRow
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Score
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.stacked

/** More than this at once is slow to draw and too much to read, so the rest waits for a tap. */
private const val FIRST_TESTS = 60
private const val FIRST_TRADES = 20

/** How a strategy has done: what its tests taught, the tests themselves, and the real trades. */
@Composable
fun StrategyRecordView(id: String) {
    val pit = LocalPit.current
    val trades = pit.ledger.book.trades.filter { it.strategy == id }.sortedByDescending { it.at }
    val tests = pit.playbook.listTests(id)
    val writeUps = pit.playbook.listWriteUps(id).size
    BlocksPage(
        "Trades and tests",
        panel = {
            if (tests.isNotEmpty()) {
                Button("Write up the tests") { pit.open(Page.WriteUpTests(id)) }
                Gap(4)
            }
        },
    ) {
        if (trades.isEmpty() && tests.isEmpty())
            Explained(
                "Nothing here yet",
                "Tests show up here, and so do trades taken on days I wait for this one.",
            )
        if (writeUps > 0)
            Block {
                Detail("What the tests taught me", "$writeUps", first = true) {
                    pit.open(Page.Taught(id))
                }
            }
        if (tests.isNotEmpty()) TestResults(tests)
        if (trades.isNotEmpty()) StrategyTrades(trades)
    }
}

@Composable
private fun TestResults(tests: List<TestTrade>) {
    val pit = LocalPit.current
    val score = Score.ofTests(tests)
    var showsAll by rememberSaveable { mutableStateOf(false) }
    val shown = if (showsAll) tests else tests.take(FIRST_TESTS)
    Group(score.all.of("test"), "${score.won} won, ${score.sum}")
    Block {
        Tiled(shown, Modifier.padding(14.dp)) { test, modifier ->
            TestBox(test, modifier) { pit.open(Page.OneTest(test.id)) }
        }
        if (shown.size < tests.size) Detail("Show all ${tests.size}") { showsAll = true }
    }
    if (score.all < Score.ENOUGH) SideNote("Under ${Score.ENOUGH} tests, luck does most of the talking.")
}

/** As many side by side as fit, all equally wide. */
@Composable
private fun <T> Tiled(items: List<T>, modifier: Modifier, item: @Composable (T, Modifier) -> Unit) =
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val smallest = if (stacked) 78.dp else 54.dp
        val columns = ((maxWidth + 6.dp) / (smallest + 6.dp)).toInt().coerceAtLeast(1)
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (row in items.chunked(columns)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (one in row) item(one, Modifier.weight(1f))
                    repeat(columns - row.size) { Box(Modifier.weight(1f)) }
                }
            }
        }
    }

/** A line along its bottom means there is a note on it. */
@Composable
private fun TestBox(test: TestTrade, modifier: Modifier, open: () -> Unit) {
    val surface = LocalSurface.current
    val hasNote = test.note.isNotEmpty()
    val says = "Test, ${test.short}, ${test.side.label} ${test.market}" + if (hasNote) ", with a note" else ""
    val noteLine = Modifier.drawBehind {
        val thick = 3.dp.toPx()
        if (hasNote) drawRect(surface.ink, Offset(0f, size.height - thick), Size(size.width, thick))
    }
    Tap(
        open,
        modifier.heightIn(min = 48.dp).border(1.dp, surface.line).then(noteLine).padding(horizontal = 3.dp),
        says = says,
        align = Alignment.Center,
    ) {
        OneLine(test.short, 16.sp, tracking = 0f, smallest = 0.5f)
    }
}

@Composable
private fun StrategyTrades(trades: List<Trade>) {
    var showsAll by rememberSaveable { mutableStateOf(false) }
    val shown = if (showsAll) trades else trades.take(FIRST_TRADES)
    Group(trades.size.of("trade"), "${Score.ofTrades(trades).won} made money")
    Block {
        shown.forEachIndexed { i, trade ->
            key(trade.id) {
                if (i > 0) Hair()
                // These are from many days, so each says which.
                TradeRow(trade, showsDay = true)
            }
        }
        if (shown.size < trades.size) Detail("Show all ${trades.size}") { showsAll = true }
    }
}

package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.floor.Asked
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Sure
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style

private enum class Doing {
    Reading,
    Choosing,
    Removing,
    Sharing,
}

/** One strategy: what to wait for, where to get in, and where it is wrong. */
@Composable
fun StrategyView(id: String) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    var doing by rememberSaveable { mutableStateOf(Doing.Reading) }
    val stop = { doing = Doing.Reading }
    Screen(
        top = {
            Behind(more = { doing = if (doing == Doing.Reading) Doing.Choosing else Doing.Reading })
            LocalPlatform.current.Back(doing != Doing.Reading, stop)
            StrategyTitle(strategy.name, if (strategy.shared) "Shared with other traders" else "")
        },
        panel = {
            when (doing) {
                Doing.Reading -> StrategyButtons(strategy, share = { doing = Doing.Sharing })
                Doing.Choosing -> StrategyOptions(id, remove = { doing = Doing.Removing }, stop)
                Doing.Removing -> RemoveStrategy(strategy, stop)
                Doing.Sharing -> ShareStrategy(strategy, stop)
            }
        },
    ) {
        Ground {
            StrategyLines(strategy, strategy.written.filter { it in StrategyLine.inTheMoment })
            Block {
                Detail("The rest of it", first = true) { pit.open(Page.RestOfStrategy(id)) }
                val record = countTradesAndTests(pit, id)
                if (record.isNotEmpty()) Detail(record) { pit.open(Page.StrategyRecord(id)) }
            }
        }
    }
}

/** "14 trades, 32 tests", or only the one there is. */
private fun countTradesAndTests(pit: Pit, id: String): String {
    val trades = pit.ledger.book.trades.count { it.strategy == id }
    val tests = pit.playbook.listTests(id).size
    val parts = listOf(trades to "trade", tests to "test").filter { (count, _) -> count > 0 }
    return parts.joinToString(", ") { (count, name) -> count.of(name) }
}

@Composable
private fun StrategyButtons(strategy: Strategy, share: () -> Unit) {
    val pit = LocalPit.current
    val test = { pit.open(Page.Testing(strategy.id)) }
    when {
        strategy.shared ->
            Beside({ Button("Test it", it, onClick = test) }) {
                Button("Stop sharing", it, outlined = true) { setShared(pit, strategy, false) }
            }
        pit.sync.isOn ->
            Beside({ Button("Test it", it, onClick = test) }) {
                Button("Share it", it, outlined = true, onClick = share)
            }
        else -> Button("Test it", onClick = test)
    }
    Gap(4)
}

private fun setShared(pit: Pit, strategy: Strategy, isShared: Boolean) =
    pit.playbook.edit(strategy.id) { it.copy(shared = isShared) }

@Composable
private fun StrategyOptions(id: String, remove: () -> Unit, close: () -> Unit) {
    val pit = LocalPit.current
    fun openPage(page: Page): () -> Unit = {
        close()
        pit.open(page)
    }
    Options(
        "Make a picture" to openPage(Page.StrategyPicture(id)),
        "Change its name" to openPage(Page.RenameStrategy(id)),
        "Remove this strategy" to remove,
        close = close,
    )
}

@Composable
private fun RemoveStrategy(strategy: Strategy, close: () -> Unit) {
    val pit = LocalPit.current
    val more = "Its tests and write-ups go too. Real trades stay in my journal."
    Sure("Remove ${strategy.name}?", more, close) {
        pit.back()
        pit.playbook.removeStrategy(strategy.id)
    }
}

@Composable
private fun ShareStrategy(strategy: Strategy, close: () -> Unit) {
    val pit = LocalPit.current
    val name = LocalPlatform.current.appName
    val more = "Anyone on $name can read these lines and copy them. My trades, tests and counts stay private."
    Asked("Share ${strategy.name}?", more, "Share these lines", close) {
        setShared(pit, strategy, true)
        close()
    }
}

/** The lines that matter before or after the trade: risk, markets, notes, and anything not written yet. */
@Composable
fun RestOfStrategyView(id: String) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    BlocksPage("The rest of it") {
        StrategyLines(strategy, strategy.written.filter { it !in StrategyLine.inTheMoment })
        if (strategy.written.size < StrategyLine.entries.size)
            Block { Detail("Add a line", first = true) { pit.open(Page.AddLine(id)) } }
    }
}

/** Written lines in one block. A tap changes one. */
@Composable
private fun StrategyLines(strategy: Strategy, lines: List<StrategyLine>) {
    val pit = LocalPit.current
    if (lines.isEmpty()) return
    Block {
        lines.forEachIndexed { i, line ->
            val words = strategy.words[line].orEmpty()
            Told(line.start, words, first = i == 0) { pit.open(Page.EditLine(strategy.id, line)) }
        }
    }
}

/** A page's name under its way back. A strategy can have a long one, so it may take two lines. */
@Composable
fun StrategyTitle(name: String, note: String = "") {
    Column(Modifier.fillMaxWidth().page().padding(top = 2.dp, bottom = 12.dp).semantics { heading() }) {
        BasicText(
            name,
            style = style((if (name.length > 18) 28 else 34).dp.fixed, Bold, -0.03f),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (note.isNotEmpty()) Ink(LocalSurface.current.soft) { Label(note, 15) }
    }
}

/** What this page was about is gone, so it closes by itself. */
@Composable
fun LeaveMissingPage() {
    val pit = LocalPit.current
    LaunchedEffect(Unit) { pit.back() }
}

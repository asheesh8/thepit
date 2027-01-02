package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.strategies.Playbook
import com.asheesh8.tradejournal.log.MarketAnswer
import com.asheesh8.tradejournal.rules.Score
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.CellRows
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.MarketTile
import com.asheesh8.tradejournal.shared.Pairs
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.rememberDraft
import com.asheesh8.tradejournal.shared.stacked
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class TestingStep {
    Board,
    Side,
    Market,
    OtherMarket,
    Risk,
    Amount,
}

@Serializable
private data class TestingDraft(
    /** Null for wherever the last run left off. */
    val step: TestingStep? = null,
    val market: String = "",
    val digits: String = "",
) {
    val amount: Int?
        get() = digits.toIntOrNull()?.takeIf { it > 0 }

    fun goTo(step: TestingStep, market: String = this.market) = TestingDraft(step, market)
}

/** Scrolling back through old charts: one tap for each trade, kept apart from real ones. */
@Composable
fun TestingView(id: String) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    val desk = pit.playbook.book.desks[id]
    var draft by rememberDraft(TestingDraft.serializer()) { TestingDraft() }
    val step = draft.step ?: if (desk == null) TestingStep.Market else TestingStep.Board
    val goTo = { next: TestingStep -> draft = draft.goTo(next) }
    /** Out of a question: to the board, or off the page when there is no board yet. */
    val leave = { if (desk == null) pit.back() else goTo(TestingStep.Board) }
    val useMarket = { market: String -> draft = draft.goTo(TestingStep.Risk, market) }
    when (step) {
        TestingStep.Board ->
            if (desk != null)
                Board(strategy, desk, other = { goTo(TestingStep.Amount) }) {
                    goTo(TestingStep.Side)
                }
        TestingStep.Side ->
            AskSide(strategy.name, leave, changeMarket = { goTo(TestingStep.Market) }) { side ->
                desk?.let { pit.playbook.setDesk(id, it.copy(side = side)) }
                goTo(TestingStep.Board)
            }
        TestingStep.Market ->
            AskMarket(
                strategy.name,
                leave,
                other = { draft = draft.goTo(TestingStep.OtherMarket, "") },
                useMarket,
            )
        TestingStep.OtherMarket ->
            AskOtherMarket(
                strategy.name,
                draft.market,
                leave,
                type = { draft = draft.copy(market = it) },
                useMarket,
            )
        TestingStep.Risk ->
            AskRisk(
                strategy.name,
                draft,
                leave,
                back = { goTo(TestingStep.Market) },
                type = { draft = draft.copy(digits = it) },
            ) { risk ->
                pit.playbook.setDesk(id, Playbook.Desk(draft.market, desk?.side ?: Side.Long, risk))
                goTo(TestingStep.Board)
            }
        TestingStep.Amount ->
            AskAmount(strategy.name, draft, leave, type = { draft = draft.copy(digits = it) }) { dollars ->
                pit.playbook.logTestInDollars(id, dollars.toDouble())
                goTo(TestingStep.Board)
            }
    }
}

// The questions

@Composable
private fun AskSide(
    name: String,
    leave: () -> Unit,
    changeMarket: () -> Unit,
    choose: (Side) -> Unit,
) =
    Asking(name, listOf(app("I’m testing it"), blank), 84, leave) {
        Tray("Which way?") {
            for (side in listOf(Side.Long, Side.Short)) Answer(side.label, 40, 62) { choose(side) }
            Answer("on another chart, or with another 1R", 24, 52, onClick = changeMarket)
        }
    }

private fun sayTesting(name: String) = listOf(app("I’m testing"), mine(name), app("on"), blank)

@Composable
private fun AskMarket(
    name: String,
    leave: () -> Unit,
    other: () -> Unit,
    choose: (String) -> Unit,
) =
    Asking(name, sayTesting(name), 64, leave) {
        Tray("On which chart?") {
            Pairs(Trade.markets + "Other") { market, modifier ->
                if (market == "Other") Answer(market, 40, 62, modifier, other)
                else MarketAnswer(market, modifier) { choose(market) }
            }
        }
    }

@Composable
private fun AskOtherMarket(
    name: String,
    typed: String,
    leave: () -> Unit,
    type: (String) -> Unit,
    choose: (String) -> Unit,
) {
    val symbol = typed.trim().uppercase()
    val use = { if (symbol.isNotEmpty()) choose(symbol) }
    Asking(name, sayTesting(name), 64, leave) {
        Tray("Which market?") {
            Line(
                "Symbol",
                typed,
                8,
                capitals = KeyboardCapitalization.Characters,
                done = use,
                set = type,
            )
            Main("Next", Modifier.padding(vertical = 12.dp), symbol.isNotEmpty(), use)
        }
    }
}

@Composable
private fun AskRisk(
    name: String,
    draft: TestingDraft,
    leave: () -> Unit,
    back: () -> Unit,
    type: (String) -> Unit,
    choose: (Int) -> Unit,
) {
    val risk = draft.amount
    val amount = risk?.let { mine(it.dollars) } ?: blank
    Asking(
        name,
        listOf(app("On"), mine(draft.market), app("I risk"), amount, app("a trade.")),
        76,
        leave,
        back,
    ) {
        Tray("That’s 1R. A trade that makes twice as much is 2R.") {
            Keypad(draft.digits, set = type)
            val label = if (risk == null) "How much?" else "Risk ${risk.dollars}"
            Main(label, Modifier.padding(vertical = 8.dp), risk != null) { risk?.let(choose) }
        }
    }
}

/** For a result that isn't a whole R. [log] gets less than zero for a loss. */
@Composable
private fun AskAmount(
    name: String,
    draft: TestingDraft,
    leave: () -> Unit,
    type: (String) -> Unit,
    log: (Int) -> Unit,
) {
    val amount = draft.amount
    Asking(name, listOf(app("It moved"), amount?.let { mine(it.dollars) } ?: blank), 84, leave) {
        Tray {
            Keypad(draft.digits, set = type)
            Gap(8)
            Beside({
                Main("Lost it", it, amount != null) { amount?.let { dollars -> log(-dollars) } }
            }) {
                Main("Made it", it, amount != null) { amount?.let(log) }
            }
            Gap(8)
        }
    }
}

// The board

/** What the tests add up to so far, and one tap for the next. */
@Composable
private fun Board(strategy: Strategy, desk: Playbook.Desk, other: () -> Unit, change: () -> Unit) {
    val pit = LocalPit.current
    val feel = LocalHapticFeedback.current
    val tests = pit.playbook.listTests(strategy.id)
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        Behind {
            val last = tests.firstOrNull()
            if (last != null) Small("Undo") { pit.playbook.removeTest(last.id) }
        }
        SumOfTests(tests, Modifier.weight(1f))
        fun log(label: String, multiple: Double): Pair<String, () -> Unit> =
            label to
                {
                    feel.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    pit.playbook.logTest(strategy.id, multiple)
                }
        Tray("What did the next one do?") {
            CellRows(
                listOf(
                    listOf(log("Lost 1R", -1.0), log("Even", 0.0), log("Made 1R", 1.0)),
                    listOf(log("Made 2R", 2.0), log("Made 3R", 3.0), "Other" to other),
                )
            )
            DeskLine(desk, change)
        }
    }
}

@Composable
private fun SumOfTests(tests: List<TestTrade>, modifier: Modifier) {
    val words =
        if (tests.isEmpty()) listOf(app("Scroll an old chart back until you find the setup."))
        else listOf(app("after"), mine(tests.size.of("test")), app("on old charts"))
    Column(modifier.fillMaxWidth().verticalScroll(rememberScrollState()).page(20.dp).padding(top = 28.dp)) {
        Huge(if (tests.isEmpty()) "0R" else Score.ofTests(tests).sum, 112)
        Words(words, 23, Modifier.padding(top = 12.dp, bottom = 16.dp))
    }
}

/** "Long MNQ, 1R is $100", and a way to change it. */
@Composable
private fun DeskLine(desk: Playbook.Desk, change: () -> Unit) {
    val side = desk.side.label.replaceFirstChar(Char::uppercase)
    val label = "$side ${desk.market}, 1R is ${desk.risk.dollars}"
    Tap(change, Modifier.fillMaxWidth().heightIn(min = 54.dp), says = "$label. Change") {
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            MarketTile(desk.market)
            Box(Modifier.weight(1f)) { Short(label, 17, weight = Bold) }
            if (!stacked) Label("Change", 17, weight = Bold, lines = 1)
        }
    }
}

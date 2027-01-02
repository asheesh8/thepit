package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.Waited
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Tray

@Composable
internal fun GoalTray(pages: ClosingPages) =
    Tray("How did last session’s note go?") {
        val next = if (pages.trades.isEmpty()) Turn.Traded else Turn.Kept
        for (option in Goal.entries) Answer(option.label, 44, 74) { pages.answer(next) { it.copy(goal = option) } }
    }

@Composable
internal fun TradedTray(pages: ClosingPages) =
    Tray("Did you trade ${if (pages.dayInWords == "today") "today" else "on ${pages.dayInWords}"}?") {
        Answer("didn’t trade", 46, 84) {
            pages.answer(if (pages.waitingFor == null) Turn.Note else Turn.Waited) {
                it.copy(traded = false, kept = null, logged = null, hit = null)
            }
        }
        Answer("traded, and didn’t log it", 33, 72) {
            pages.answer(Turn.Kept) { it.copy(traded = true, waited = null) }
        }
    }

@Composable
internal fun WaitedTray(pages: ClosingPages) =
    Tray("What happened to your setup?") {
        for (option in Waited.entries) Answer(option.label, 38, 70) {
            pages.answer(Turn.Note) { it.copy(waited = option) }
        }
    }

@Composable
internal fun KeptTray(pages: ClosingPages) {
    val limits = pages.limits
    Tray("Did you keep your limits?" + sayWhatWasLogged(pages.trades, limits)) {
        for (option in Limits.entries) Answer(option.label, 36, 60) {
            pages.answer(Turn.Hit) {
                it.copy(kept = option, stop = limits, logged = Closing.broken(pages.trades, limits))
            }
        }
    }
}

/** Puts what was logged next to the question. The answer is still theirs. */
private fun sayWhatWasLogged(trades: List<Trade>, limits: Stop?): String {
    val count = trades.size
    if (limits == null || count == 0) return ""
    val lost = -trades.low
    return when {
        limits.trades == 0 -> " You said you wouldn’t trade, and logged ${count.of("trade")}."
        lost > limits.loss -> " You logged ${lost.dollars} lost against a ${limits.loss.dollars} stop."
        Closing.broken(trades, limits) == Limits.PastLoss ->
            " You reached your ${limits.loss.dollars} stop, then traded again."
        count > limits.trades -> " You logged ${count.of("trade")} against a limit of ${limits.trades}."
        else -> ""
    }
}

@Composable
internal fun HitTray(pages: ClosingPages) =
    Tray("How hard did ${pages.dayInWords} hit you?") {
        val next = if (pages.account == null) Turn.Note else Turn.Balance
        for (option in Hit.entries) Answer(option.label, 44, 70) { pages.answer(next) { it.copy(hit = option) } }
    }

@Composable
internal fun BalanceTray(pages: ClosingPages, account: PropAccount) {
    if (pages.at.fixing) return TypeTheBalance(pages, account)
    Tray("Is this where ${account.name} closed?") {
        Huge(account.balance.balance, 110, Modifier.padding(top = 10.dp, bottom = 20.dp))
        Main("Yes, ${account.balance.balance}") {
            pages.at = pages.at.copy(balance = account.balance).go(Turn.Note)
        }
        Plain("No, fix it") { pages.at = pages.at.copy(digits = "", fixing = true) }
    }
}

@Composable
private fun TypeTheBalance(pages: ClosingPages, account: PropAccount) = Tray {
    val digits = pages.at.digits
    val typed = digits.toIntOrNull()
    Keypad(digits, minus = account.start == 0) { pages.at = pages.at.copy(digits = it) }
    Main(
        if (typed == null) "Where did it close?" else "It closed at ${typed.balance}",
        Modifier.padding(vertical = 8.dp),
        typed != null,
    ) {
        pages.at = pages.at.copy(balance = typed).go(Turn.Note)
    }
}

@Composable
internal fun NoteTray(pages: ClosingPages) =
    Tray("One line to yourself for next session. You’ll see it before you check in.") {
        val closing = pages.closing
        val sign = { pages.at = pages.at.go(Turn.Sign) }
        Line("Next time", closing.note, done = sign) {
            pages.at = pages.at.copy(closing = pages.closing.copy(note = it))
        }
        val label = if (closing.note.isBlank()) "Nothing to add" else "That’s it"
        Main(label, Modifier.padding(top = 12.dp), onClick = sign)
        val goal = closing.goalNote
        if (goal != null && closing.note.isEmpty())
            Plain("Same as last time", Modifier.fillMaxWidth(), align = Alignment.Center) {
                pages.answer(Turn.Sign) { it.copy(note = goal) }
            }
        else Gap(12)
    }

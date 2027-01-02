package com.asheesh8.tradejournal.log

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Kind
import com.asheesh8.tradejournal.rules.Handled
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Tray

@Composable
internal fun KindTray(pages: LogPages) =
    Tray("How did it go?") {
        for (option in Kind.entries) Answer(option.label, 46, 76) {
            pages.set(pages.at.copy(kind = option).go(if (option == Kind.Even) Ask.Market else Ask.Amount))
        }
    }

@Composable
internal fun AmountTray(pages: LogPages) = Tray {
    val at = pages.at
    val made = if (at.kind == Kind.Lost) "lost" else "made"
    Keypad(at.digits) { pages.at = pages.at.copy(digits = it) }
    Main(
        if (at.amount > 0) "I $made ${at.amount.dollars}" else "How much?",
        Modifier.padding(vertical = 8.dp),
        at.amount > 0,
    ) {
        pages.set(pages.at.go(Ask.Market))
    }
}

@Composable
internal fun PlanTray(pages: LogPages) {
    val checkIn = LocalPit.current.checkIn
    val waitingFor = checkIn.waitingFor
    val plan =
        when {
            checkIn.signedAt == null -> ""
            waitingFor == null -> "\nYou said no trade today."
            else -> "\nYou were waiting for $waitingFor."
        }
    Tray("Was that trade in your plan?$plan") {
        Answer("in my plan", 46, 84) { pages.set(pages.at.copy(inPlan = true, tag = null).go(Ask.Handled)) }
        Answer("not in my plan", 46, 84) { pages.set(pages.at.copy(inPlan = false, handled = null).go(Ask.Tag)) }
    }
}

@Composable
internal fun TagTray(pages: LogPages) =
    Tray("What happened?") {
        for (option in Tag.entries) Answer(option.label, 33, 55) { pages.finish(pages.at.copy(tag = option)) }
    }

@Composable
internal fun HandledTray(pages: LogPages) =
    Tray("Once you were in, what did you do?") {
        for (option in Handled.entries) Answer(option.label, 38, 66) { pages.finish(pages.at.copy(handled = option)) }
    }

@Composable
internal fun WantTray(pages: LogPages) =
    Tray("What do you want right now?") {
        for (option in Want.entries) Answer(option.label, 46, 84) { pages.save(option) }
    }

@Composable
internal fun AccountTray(pages: LogPages) =
    Tray("Which account?") {
        val choose = { id: String? -> pages.at = pages.at.copy(account = id, choosing = Choosing.Market) }
        Many(300) {
            for (option in LocalPit.current.ledger.book.accounts) Answer(option.name, 30, 58) { choose(option.id) }
            Answer("None of them", 30, 58) { choose(null) }
        }
    }

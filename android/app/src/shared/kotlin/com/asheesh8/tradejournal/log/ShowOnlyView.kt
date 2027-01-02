package com.asheesh8.tradejournal.log

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Small

private enum class Filter {
    Plan,
    Session,
    Account,
}

/** Which trades Journal shows. */
@Composable
fun ShowOnlyView() {
    val pit = LocalPit.current
    val filter = pit.tradeFilter
    val accounts = pit.ledger.book.accounts
    var choosing by rememberSaveable { mutableStateOf<Filter?>(null) }
    fun choose(new: TradeFilter) {
        pit.tradeFilter = new
        choosing = null
    }
    Screen(
        top = {
            Behind { if (filter.isOn) Small("Show every trade") { choose(TradeFilter()) } }
            LocalPlatform.current.Back(choosing != null) { choosing = null }
            Heading("Show only")
        },
        panel = {
            when (choosing) {
                null -> ShowThem(filter)
                Filter.Plan ->
                    Options(
                        "Not in my plan" to { choose(filter.copy(inPlan = false)) },
                        "In my plan" to { choose(filter.copy(inPlan = true)) },
                        "Any" to { choose(filter.copy(inPlan = null)) },
                        close = { choosing = null },
                    )
                Filter.Session ->
                    Many(330) {
                        val sessions = Session.entries.map { it.title to { choose(filter.copy(session = it)) } }
                        Options(
                            *sessions.toTypedArray(),
                            "Any" to { choose(filter.copy(session = null)) },
                            close = { choosing = null },
                        )
                    }
                Filter.Account ->
                    Many(330) {
                        val names = accounts.map { it.name to { choose(filter.copy(account = it.id)) } }
                        Options(
                            *names.toTypedArray(),
                            "Any" to { choose(filter.copy(account = null)) },
                            close = { choosing = null },
                        )
                    }
            }
        },
    ) {
        Ground {
            Block {
                val plan =
                    when (filter.inPlan) {
                        null -> "Any"
                        true -> "In my plan"
                        false -> "Not in my plan"
                    }
                Detail("In the plan?", plan, first = true) { choosing = Filter.Plan }
                Detail("Session", filter.session?.title ?: "Any") { choosing = Filter.Session }
                if (accounts.size > 1)
                    Detail("Account", pit.ledger.account(filter.account)?.name ?: "Any") { choosing = Filter.Account }
            }
        }
    }
}

@Composable
private fun ShowThem(filter: TradeFilter) {
    val pit = LocalPit.current
    val found = pit.ledger.book.trades.filter(filter::shows)
    Button(
        if (found.isEmpty()) "No trades like that" else "Show ${found.size.of("trade")}, ${found.net.signedDollars}",
        onClick = pit::back,
    )
    Gap(4)
}

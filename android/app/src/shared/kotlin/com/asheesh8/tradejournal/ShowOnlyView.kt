package com.asheesh8.tradejournal

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.signedDollars

private enum class Filter {
    Plan,
    Session,
    Account,
}

/** Which trades Journal shows. */
@Composable
fun ShowOnlyView() {
    val pit = LocalPit.current
    val sift = pit.sift
    val accounts = pit.ledger.book.accounts
    var choosing by rememberSaveable { mutableStateOf<Filter?>(null) }
    fun choose(new: Sift) {
        pit.sift = new
        choosing = null
    }
    Screen(
        top = {
            Behind { if (sift.isOn) Small("Show every trade") { choose(Sift()) } }
            LocalPlatform.current.Back(choosing != null) { choosing = null }
            Heading("Show only")
        },
        panel = {
            when (choosing) {
                null -> ShowThem(sift)
                Filter.Plan ->
                    Options(
                        "Not in my plan" to { choose(sift.copy(plan = false)) },
                        "In my plan" to { choose(sift.copy(plan = true)) },
                        "Any" to { choose(sift.copy(plan = null)) },
                        close = { choosing = null },
                    )
                Filter.Session ->
                    Many(330) {
                        val sessions = Session.entries.map { it.title to { choose(sift.copy(session = it)) } }
                        Options(
                            *sessions.toTypedArray(),
                            "Any" to { choose(sift.copy(session = null)) },
                            close = { choosing = null },
                        )
                    }
                Filter.Account ->
                    Many(330) {
                        val names = accounts.map { it.name to { choose(sift.copy(account = it.id)) } }
                        Options(
                            *names.toTypedArray(),
                            "Any" to { choose(sift.copy(account = null)) },
                            close = { choosing = null },
                        )
                    }
            }
        },
    ) {
        Ground {
            Block {
                val plan =
                    when (sift.plan) {
                        null -> "Any"
                        true -> "In my plan"
                        false -> "Not in my plan"
                    }
                Detail("In the plan?", plan, first = true) { choosing = Filter.Plan }
                Detail("Session", sift.session?.title ?: "Any") { choosing = Filter.Session }
                if (accounts.size > 1)
                    Detail("Account", pit.ledger.account(sift.account)?.name ?: "Any") { choosing = Filter.Account }
            }
        }
    }
}

@Composable
private fun ShowThem(sift: Sift) {
    val pit = LocalPit.current
    val found = pit.ledger.book.trades.filter(sift::takes)
    Button(
        if (found.isEmpty()) "No trades like that" else "Show ${found.size.of("trade")}, ${found.net.signedDollars}",
        onClick = pit::back,
    )
    Gap(4)
}

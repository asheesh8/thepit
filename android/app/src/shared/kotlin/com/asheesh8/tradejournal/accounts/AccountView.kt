package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.navigation.JournalPart
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Sure

/** One account: what is left, and the scale it is left on. */
@Composable
fun AccountView(id: String) {
    val pit = LocalPit.current
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    val isRuleUnknown = account.rule == LimitRule.Unknown
    var choosing by rememberSaveable { mutableStateOf(false) }
    var removing by rememberSaveable { mutableStateOf(false) }
    Screen(
        top = {
            Behind(
                more = {
                    choosing = !choosing
                    removing = false
                }
            )
            LocalPlatform.current.Back(choosing || removing) {
                choosing = false
                removing = false
            }
            Heading(account.name)
        },
        panel = {
            when {
                removing ->
                    Sure("Remove ${account.name}?", sayWhatStays(pit.ledger.tradesOf(id)), { removing = false }) {
                        pit.ledger.removeAccount(id)
                        if (pit.tradeFilter.account == id) pit.tradeFilter = pit.tradeFilter.copy(account = null)
                        pit.back()
                    }
                choosing ->
                    Options(
                        "See its trades" to
                            {
                                pit.tradeFilter = TradeFilter(account = id)
                                pit.part = JournalPart.Trades
                                pit.show(Tab.Journal)
                            },
                        "Change its name" to { pit.open(Page.Rules(id)) },
                        "Remove this account" to
                            {
                                choosing = false
                                removing = true
                            },
                        close = { choosing = false },
                    )
                else -> {
                    if (isRuleUnknown) Button("Add its rules") { pit.open(Page.Rules(id)) }
                    else Button("Update the balance") { pit.page = Page.Balance(id) }
                    Gap(4)
                }
            }
        },
    ) {
        Ground {
            WhatIsLeft(account)
            Block {
                if (!isRuleUnknown) {
                    Detail("Balance", account.balance.balance, first = true) { pit.page = Page.Balance(id) }
                    Detail("How its limit moves") { pit.open(Page.LimitMoves(id)) }
                }
                Detail("Fees and payouts", first = isRuleUnknown) { pit.open(Page.FeesAndPayouts) }
            }
        }
    }
}

private fun Ledger.tradesOf(account: String) = book.trades.count { it.account == account }

private fun sayWhatStays(trades: Int) =
    when (trades) {
        0 -> "It has no trades."
        1 -> "Its trade stays in the journal. You can move it to another account."
        else -> "Its $trades trades stay in the journal. You can move them to another account."
    }

@Composable
private fun WhatIsLeft(account: PropAccount) {
    val day = LocalPit.current.day
    val fails = account.limit
    Block {
        Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 20.dp, bottom = 16.dp)) {
            if (account.room(day) == null && !account.failed) {
                Typed(
                    "I can’t say what’s left until I know how its limit moves. " +
                        "The firm’s dashboard shows it as maximum loss limit or trailing drawdown.",
                    18,
                )
                return@Column
            }
            Huge(account.sayRoom(day), 116, width = LocalWidth.current - 4.dp)
            Label(account.explainRoom(day), 20, Modifier.padding(top = 14.dp), Regular)
            if (fails != null && !account.failed) {
                val passes = account.target?.let { account.start + it }?.takeIf { it > account.balance }
                AccountScale(fails, account.balance, account.mark, passes, Modifier.padding(top = 20.dp))
            }
        }
    }
}

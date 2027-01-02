package com.asheesh8.tradejournal.accounts

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Screen

/** How an account's limit moves, and the numbers that follow from it. */
@Composable
fun LimitMovesView(id: String) {
    val pit = LocalPit.current
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    val room = account.room(pit.day) ?: 0
    val toTarget = account.toTarget?.takeIf { !account.failed }
    Screen({
        Behind()
        Heading("How its limit moves")
    }) {
        Ground {
            Block { Said(sayHowLimitMoves(account), 20) }
            val numbers =
                listOfNotNull(
                    if (account.maxLoss > room) "Room gone" to (account.maxLoss - room).dollars else null,
                    toTarget?.let { "Still to make, to pass" to if (it == 0) "Done" else it.dollars },
                    account.dailyLoss?.let { "The firm stops my day at" to it.dollars },
                )
            if (numbers.isNotEmpty())
                Block {
                    numbers.forEachIndexed { i, (name, value) -> Detail(name, value, first = i == 0, open = null) }
                }
            Block {
                Detail("Its rules", account.rulesChecked?.let { "read on $it" } ?: "typed by me", first = true) {
                    pit.open(Page.Rules(id))
                }
            }
        }
    }
}

private fun sayHowLimitMoves(account: PropAccount): String {
    val limit = account.limit ?: return ""
    if (account.isLocked) return "It has stopped moving, at ${limit.balance}."
    if (!account.rule.follows) return "It never moves. It stays at ${limit.balance}."
    val stops = account.lock?.let { ", and stops rising at ${it.balance}" } ?: ""
    return if (account.countsOpenProfit)
        "It follows the highest it’s been, ${account.mark.balance}$stops. " +
            "Open profit counts, so check it after a big winner."
    else "It follows my highest close, ${account.mark.balance}$stops."
}

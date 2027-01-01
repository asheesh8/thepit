package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.moveTrades
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.tradesWithoutTheirAccount

/** The account of one trade, chosen from its own page. */
@Composable
fun AccountOfTradeView(id: String) {
    val trade =
        LocalPit.current.ledger.book.trades.firstOrNull { it.id == id } ?: return LeaveMissingPage()
    ChooseAccount(listOf(trade), trade.what)
}

/** One account for every trade whose own account was removed. */
@Composable
fun TradesWithoutAccountView() {
    val trades = LocalPit.current.ledger.book.tradesWithoutTheirAccount
    ChooseAccount(trades, trades.size.of("trade"))
}

@Composable
private fun ChooseAccount(trades: List<Trade>, about: String) {
    val pit = LocalPit.current
    val accounts = pit.ledger.book.accounts
    fun sayIfNow(account: String?) =
        if (trades.isNotEmpty() && trades.all { it.account == account }) "Now" else ""
    fun choose(account: String?) {
        pit.back()
        pit.ledger.moveTrades(trades, account)
    }
    Screen({
        Behind()
        Heading("Which account?", about)
    }) {
        Ground {
            Block {
                accounts.forEachIndexed { i, account ->
                    Detail(
                        account.nameWithoutSize,
                        sayIfNow(account.id),
                        first = i == 0,
                        tile = { SizeTile(account) },
                        spokenName = account.name,
                    ) {
                        choose(account.id)
                    }
                }
                Detail("No account", sayIfNow(null), first = accounts.isEmpty()) { choose(null) }
            }
            SideNote("A balance changes too, unless you typed it after the trade.")
        }
    }
}

package com.asheesh8.tradejournal.rules

/** Moving trades from one account to another, such as after an account was removed and a new one took its place. */

/** Trades logged on an account that is gone. A trade logged on no account isn't one of them. */
val LedgerBook.tradesWithoutTheirAccount: List<Trade>
    get() {
        val known = accounts.map { it.id }.toSet()
        return trades.filter { it.account != null && it.account !in known }
    }

/** Undoes a trade on its account, once the trade is off it. A balance typed since already says what is left. */
internal fun LedgerBook.takeBack(trade: Trade): LedgerBook =
    update(trade.account) { account ->
        if (account.typedAt >= trade.at) return@update account
        val own = trades.filter { it.account == trade.account && it.at > account.typedAt }
        account.undo(trade.result, dip = own.low - own.net)
    }

/** Gives a trade to another account, or to none. Both balances follow, as if it had been logged there. */
private fun LedgerBook.move(tradeId: String, newAccount: String?): LedgerBook {
    val trade = trades.firstOrNull { it.id == tradeId } ?: return this
    if (trade.account == newAccount) return this
    val moved = trades.map { if (it.id == tradeId) it.copy(account = newAccount) else it }
    return copy(trades = moved).takeBack(trade).update(newAccount) { account ->
        // A balance typed after the trade already has the trade in it.
        if (account.typedAt < trade.at) account.traded(trade.result, trade.day) else account
    }
}

fun LedgerBook.moveTrades(trades: List<Trade>, newAccount: String?) =
    trades.fold(this) { book, trade -> book.move(trade.id, newAccount) }

package com.asheesh8.tradejournal.rules

/**
 * Moving trades from one account to another, such as after an account was removed and a new one
 * took its place.
 */

/** Trades logged on an account that is gone. A trade logged on no account isn't one of them. */
val Ledger.Book.tradesWithoutTheirAccount: List<Trade>
    get() {
        val known = accounts.map { it.id }.toSet()
        return trades.filter { it.account != null && it.account !in known }
    }

/**
 * Undoes a trade on its account, once the trade is off it. A balance typed since already says what
 * is left.
 */
internal fun Ledger.Book.takeBack(trade: Trade): Ledger.Book =
    account(trade.account) { account ->
        if (account.typedAt >= trade.at) return@account account
        val own = trades.filter { it.account == trade.account && it.at > account.typedAt }
        account.undo(trade.result, dip = own.low - own.net)
    }

/**
 * Gives a trade to another account, or to none. Both balances follow, as if it had been logged
 * there.
 */
private fun Ledger.Book.move(tradeId: String, newAccount: String?): Ledger.Book {
    val trade = trades.firstOrNull { it.id == tradeId } ?: return this
    if (trade.account == newAccount) return this
    val moved = trades.map { if (it.id == tradeId) it.copy(account = newAccount) else it }
    return copy(trades = moved).takeBack(trade).account(newAccount) { account ->
        // A balance typed after the trade already has the trade in it.
        if (account.typedAt < trade.at) account.traded(trade.result, trade.day) else account
    }
}

fun Ledger.moveTrades(trades: List<Trade>, newAccount: String?) = change { book ->
    trades.fold(book) { next, trade -> next.move(trade.id, newAccount) }
}

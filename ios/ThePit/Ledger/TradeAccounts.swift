import Foundation

/// Moving trades from one account to another, such as after an account was removed and a new one took its place.
extension Ledger.Book {
    /// Trades logged on an account that is gone. A trade I logged on no account isn't one of them.
    var tradesWithoutTheirAccount: [Trade] {
        let known = Set(accounts.map(\.id))
        return trades.filter { trade in trade.account.map { !known.contains($0) } ?? false }
    }

    /// Gives a trade to another account, or to none. Both balances follow, as if it had been logged there.
    mutating func move(_ id: UUID, to account: UUID?) {
        guard let index = trades.firstIndex(where: { $0.id == id }), trades[index].account != account else { return }
        let trade = trades[index]
        trades[index].account = account
        takeBack(trade)

        // A balance typed after the trade already has the trade in it.
        guard let new = accounts.firstIndex(where: { $0.id == account }), accounts[new].typedAt < trade.at else {
            return
        }
        accounts[new].traded(trade.result, on: trade.day)
    }
}

extension Ledger {
    func move(_ trades: [Trade], to account: UUID?) {
        change { book in
            for trade in trades { book.move(trade.id, to: account) }
        }
    }
}

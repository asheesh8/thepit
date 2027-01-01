import Foundation

/// What today allows, worked out from the signed check-in, the trades and the account.
struct DayState: Equatable {
    enum Page: Equatable {
        case notCheckedIn(started: Bool)
        case notTrading
        case hold(Hold)
        case open
        case stopped(Why)
        case closed
    }
    enum Why: Equatable {
        case loss, trades, account, chose
        /// They signed that they wouldn’t trade, and did.
        case noTrade
        /// Stopping because they felt like it isn't an alarm.
        func isRed(_ ledger: Ledger) -> Bool { self != .chose || ledger.book.hold != nil }
    }
    enum Smallest: Equatable { case stop, account, daily }

    var page: Page
    /// Dollars that can still be lost today.
    var left = 0
    var tradesLeft = 0
    /// Which limit is the nearest one.
    var nearest = Smallest.stop
    var net = 0
    var count = 0
    var account: PropAccount?

    init(checkIn: CheckIn, ledger: Ledger, day: TradingDay) {
        let trades = ledger.trades(on: day)
        net = trades.reduce(0) { $0 + $1.result }
        count = trades.count
        page = .open
        if ledger.closing(day) != nil { page = .closed; return }
        guard checkIn.signedAt != nil else {
            page = ledger.book.hold.map { .hold($0) } ?? .notCheckedIn(started: checkIn.sleep != nil)
            return
        }
        account = checkIn.account.flatMap { ledger.account(named: $0.name) }
        if let stop = checkIn.stop {
            // A win never buys a bigger loss.
            left = min(stop.loss, stop.loss + net)
            tradesLeft = stop.trades - count
        }
        if let room = account?.room(on: day), room < left { left = room; nearest = .account }
        if let account, let daily = account.dailyLoss {
            let spent = trades.filter { $0.account == account.id }.reduce(0) { $0 + $1.result }
            if daily + min(0, spent) < left { left = daily + min(0, spent); nearest = .daily }
        }
        left = max(0, left)
        tradesLeft = max(0, tradesLeft)

        if account?.failed == true { page = .stopped(.account) }
        else if ledger.book.doneDay == day { page = .stopped(.chose) }
        else if checkIn.notTrading { page = count == 0 ? .notTrading : .stopped(.noTrade) }
        else if left == 0 { page = .stopped(nearest == .account ? .account : .loss) }
        else if tradesLeft == 0 { page = .stopped(.trades) }
        else if let hold = ledger.book.hold { page = hold.promise == .stopForDay && hold.signed ? .stopped(.chose) : .hold(hold) }
    }
}

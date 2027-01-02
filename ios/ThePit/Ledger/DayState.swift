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
        /// They signed that two losses in a row end the day.
        case promised
        /// They chose to stop, and then traded.
        case again
        /// They signed that they wouldn’t trade, and did.
        case noTrade
        /// They closed the day, and then traded.
        case reopened
        /// Stopping because they felt like it isn't an alarm.
        static func stopping(after done: Int?, count: Int) -> Why { done.map { count > $0 } ?? false ? .again : .chose }
    }
    enum Smallest: Equatable { case stop, account, daily }

    var page: Page
    /// Dollars that can still be lost today.
    var left = 0
    var tradesLeft = 0
    /// Which limit is the nearest one.
    var nearest = Smallest.stop
    var net = 0
    /// What the accounts lost today that isn't in the log, as zero or less.
    var unlogged = 0
    /// The most the day was down.
    var low = 0
    var count = 0
    var account: PropAccount?

    init(checkIn: CheckIn, ledger: Ledger, day: TradingDay) {
        let trades = ledger.trades(on: day)
        net = trades.net
        low = trades.low
        count = trades.count
        page = .open
        if ledger.closing(day) != nil {
            page = .closed
            return
        }
        let reopened = ledger.book.reopened?.day == day
        let done = ledger.book.doneDay == day
        let stopped = Why.stopping(after: ledger.book.doneCount, count: count)
        guard checkIn.signedAt != nil else {
            page =
                reopened
                ? .stopped(.reopened)
                : done
                    ? .stopped(stopped)
                    : ledger.book.hold.map { .hold($0) } ?? .notCheckedIn(started: checkIn.sleep != nil)
            return
        }
        let main = checkIn.account.flatMap { ledger.account(named: $0.name) }
        account = main
        // The account from the morning, and any other one traded today.
        let used =
            [main].compactMap { $0 }
            + ledger.book.accounts.filter { other in other.id != main?.id && trades.contains { $0.account == other.id }
            }
        unlogged = used.reduce(0) { $0 + ($1.unlogged ?? 0) }
        if let stop = checkIn.stop {
            // A win never buys a bigger loss, and never reopens a day that reached its stop.
            left = low <= -stop.loss ? 0 : min(stop.loss, stop.loss + net + unlogged)
            tradesLeft = stop.trades - count
        }
        for account in used {
            if let room = account.room(on: day), room < left {
                left = room
                nearest = .account
                self.account = account
            }
            if let daily = account.dailyLoss {
                let own = trades.filter { $0.account == account.id }
                let rest = own.low <= -daily ? 0 : daily + min(0, own.net + (account.unlogged ?? 0))
                if rest < left {
                    left = rest
                    nearest = .daily
                    self.account = account
                }
            }
        }
        left = max(0, left)
        tradesLeft = max(0, tradesLeft)

        if let failed = used.first(where: \.failed) {
            account = failed
            page = .stopped(.account)
        } else if checkIn.notTrading {
            page = count == 0 ? .notTrading : .stopped(.noTrade)
        } else if left == 0 {
            page = .stopped(nearest == .account ? .account : .loss)
        } else if tradesLeft == 0 {
            page = .stopped(.trades)
        } else if reopened {
            page = .stopped(.reopened)
        } else if done {
            page = .stopped(stopped)
        } else if let hold = ledger.book.hold {
            page = hold.promise == .stopForDay && hold.signed ? .stopped(.promised) : .hold(hold)
        }
    }
}

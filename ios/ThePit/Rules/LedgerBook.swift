import Foundation

/// Everything in the journal, and the rules for what each change does to the rest of it. `Ledger` keeps it in a file.
struct LedgerBook: Codable, Equatable {
    var accounts: [PropAccount] = []
    var trades: [Trade] = []
    var closings: [Closing] = []
    var money: [Money] = []
    var weeks: [WeekNote] = []
    var hold: Hold?
    /// A day the trader stopped before reaching a limit.
    var doneDay: TradingDay?
    /// How many trades there were when they stopped.
    var doneCount: Int?
    /// A day that was closed and then traded again, kept until it is closed again.
    var reopened: Closing?
    /// The last account and room the check-in handed over.
    var taken: Taken?
    /// The last account taken off the list, kept for the rest of its trading day in case it was a mistake.
    var removedAccount: PropAccount?

    struct Taken: Codable, Equatable {
        var day: TradingDay
        var account: Account
    }
}

// MARK: Reading

extension LedgerBook {
    func trades(on day: TradingDay) -> [Trade] { trades.filter { $0.day == day } }
    func closing(_ day: TradingDay) -> Closing? { closings.first { $0.day == day } }

    /// Losses since the last trade that did not lose.
    func lossesInARow(on day: TradingDay) -> Int { trades(on: day).reversed().prefix { $0.lost }.count }

    /// How long they stayed away after the day's first two losses in a row. Nil if that never happened, or nothing
    /// followed.
    func minutesAway(on day: TradingDay) -> Int? {
        let trades = trades(on: day)
        for i in trades.indices.dropFirst() where trades[i].lost && trades[i - 1].lost && i + 1 < trades.count {
            return max(0, Int(trades[i + 1].at.timeIntervalSince(trades[i].at) / 60))
        }
        return nil
    }

    /// What last time's self wrote for today.
    func noteForToday(_ day: TradingDay) -> (day: TradingDay, note: String)? {
        (closings + [reopened].compactMap { $0 }).filter { $0.day < day }.max { $0.day < $1.day }.flatMap {
            $0.note.isEmpty ? nil : ($0.day, $0.note)
        }
    }

    func account(named name: String) -> PropAccount? { accounts.first { $0.name == name } }
    func account(_ id: UUID?) -> PropAccount? { accounts.first { $0.id == id } }

    /// Accounts go by their names, so a second one with the same name becomes "Apex 50K #2".
    func freeName(like name: String) -> String {
        guard account(named: name) != nil else { return name }
        var number = 2
        while account(named: "\(name) #\(number)") != nil { number += 1 }
        return "\(name) #\(number)"
    }

    /// The account that can still be brought back. Nil once another one has its name.
    var returnableAccount: PropAccount? {
        removedAccount.flatMap { account(named: $0.name) == nil ? $0 : nil }
    }

    /// Accounts the check-in can fill in, the last one used first.
    func rooms(on day: TradingDay, last: String?) -> [Account] {
        accounts.compactMap { account in
            guard !account.failed, let room = account.room(on: day), room > 0 else { return nil }
            return Account(name: account.name, room: room)
        }
        .sorted { a, b in a.name == last && b.name != last }
    }
}

// MARK: Changes

extension LedgerBook {
    /// Moves every account on to today's trading day.
    mutating func open(_ day: TradingDay) {
        for index in accounts.indices { accounts[index].roll(to: day) }
        if let hold, hold.day != day { self.hold = nil }
        if let removedAccount, removedAccount.day < day { self.removedAccount = nil }
    }

    /// I chose to stop. A trade after this is told apart by the count.
    mutating func stopForToday(_ day: TradingDay) {
        let count = trades(on: day).count
        hold = nil
        doneDay = day
        doneCount = count
    }

    /// The walk is over, or I chose to go on without it.
    mutating func endHold() {
        hold = nil
    }

    /// The week's one thing to change, in place of what I wrote for that week before.
    mutating func keep(_ note: WeekNote) {
        weeks.removeAll { $0.week == note.week }
        weeks.append(note)
    }

    mutating func add(_ trade: Trade, promise: CheckIn.Promise?, now: Date = Clock.now) {
        open(trade.day)
        // A trade after the close opens the day again. What was written comes back at the next close.
        if let i = closings.firstIndex(where: { $0.day == trade.day }) {
            reopened = closings.remove(at: i)
        }
        trades.append(trade)
        if let i = accounts.firstIndex(where: { $0.id == trade.account }) {
            accounts[i].traded(trade.result)
        }
        guard trade.lost else { return }
        let reason: Hold.Reason? =
            lossesInARow(on: trade.day) >= 2 ? .twoLosses : trade.want == .moneyBack ? .moneyBack : nil
        guard let reason else { return }
        // A day their own promise already ended stays ended.
        if let hold, hold.day == trade.day, hold.signed, hold.promise == .stopForDay { return }
        // They signed that two losses end the day. Wanting the money back after one only brings the walk.
        let kept = reason == .moneyBack && promise == .stopForDay ? .walkAway : promise ?? .walkAway
        hold = Hold(
            day: trade.day,
            promise: kept,
            reason: reason,
            signed: promise != nil,
            until: now.addingTimeInterval(Double(CheckIn.walkMinutes) * 60)
        )
    }

    mutating func write(note: String, on trade: UUID) {
        edit(trade) { $0.note = note.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    mutating func write(details: TradeDetails, on trade: UUID) {
        edit(trade) { $0.details = details.isEmpty ? nil : details }
    }

    /// Nil says it was a trade of none of my strategies.
    mutating func link(_ trade: UUID, to strategy: UUID?) {
        edit(trade) { $0.strategy = strategy }
    }

    mutating func markChart(on trade: UUID) {
        edit(trade) { $0.hasChart = true }
    }

    private mutating func edit(_ trade: UUID, _ edit: (inout Trade) -> Void) {
        guard let index = trades.firstIndex(where: { $0.id == trade }) else { return }
        edit(&trades[index])
    }

    /// Takes a trade back out, and out of its account unless the balance was typed since.
    mutating func remove(_ trade: Trade) {
        trades.removeAll { $0.id == trade.id }
        takeBack(trade)
        let left = trades.filter { $0.day == trade.day }
        // The reason for the walk may have been the mistake.
        if let walk = hold, walk.day == trade.day {
            let twoInARow = zip(left, left.dropFirst()).contains { $0.lost && $1.lost }
            let stillHolds = walk.reason == .twoLosses ? twoInARow : left.contains { $0.want == .moneyBack }
            if !stillHolds { hold = nil }
        }
        if let closed = reopened, closed.day == trade.day, left.count <= closed.count ?? 0 {
            closings.append(closed)
            reopened = nil
        }
        for i in closings.indices where closings[i].day == trade.day && closings[i].stop != nil {
            closings[i].logged = Closing.broken(left, stop: closings[i].stop)
        }
    }

    mutating func update(_ account: UUID, _ edit: (inout PropAccount) -> Void) {
        if let i = accounts.firstIndex(where: { $0.id == account }) { edit(&accounts[i]) }
    }

    mutating func add(_ account: PropAccount) {
        accounts.append(account)
    }

    /// The balance the firm shows now. `closed` when it is the day's last one.
    mutating func type(balance: Int, for id: UUID, closed: Bool, checkIn: CheckIn) {
        guard let account = account(id) else { return }
        // Once I signed for today, the check-in or a trade said what this account had. Any extra drop is from today.
        let isSigned = checkIn.signedAt != nil
        let isFromCheckIn = checkIn.account?.name == account.name
        let wasTradedToday = trades(on: checkIn.day).contains { $0.account == id }
        update(id) { $0.type(balance: balance, closed: closed, counts: isSigned && (isFromCheckIn || wasTradedToday)) }
    }

    /// Gives an account a new name everywhere the journal mentions it.
    /// Fees and payouts point to their account by name, so they have to move with it.
    mutating func renameAccount(_ id: UUID, to newName: String) {
        guard let oldName = account(id)?.name else { return }
        for i in accounts.indices where accounts[i].id == id {
            accounts[i].name = newName
        }
        for i in money.indices where money[i].account == oldName {
            money[i].account = newName
        }
        if taken?.account.name == oldName {
            taken?.account.name = newName
        }
    }

    /// Takes an account off the list. Its trades stay, and it can be brought back until the next session.
    mutating func remove(account id: UUID) {
        guard let i = accounts.firstIndex(where: { $0.id == id }) else { return }
        removedAccount = accounts.remove(at: i)
    }

    /// Puts it back as it was. Its trades still know it, because it keeps its id.
    mutating func bringBackAccount() {
        guard let account = returnableAccount else { return }
        accounts.append(account)
        removedAccount = nil
    }

    mutating func close(_ closing: Closing) {
        closings.removeAll { $0.day == closing.day }
        closings.append(closing)
        if reopened?.day == closing.day { reopened = nil }
        hold = nil
    }

    mutating func add(_ entry: Money) {
        money.append(entry)
        if entry.kind == .payout, let i = accounts.firstIndex(where: { $0.name == entry.account }) {
            accounts[i].paidOut(entry.amount)
        }
    }

    mutating func remove(_ entry: Money) {
        money.removeAll { $0.id == entry.id }
        if entry.kind == .payout, let i = accounts.firstIndex(where: { $0.name == entry.account }) {
            accounts[i].traded(entry.amount)
        }
    }

    /// The check-in asks for one account and its room. Keep both sides saying the same number.
    mutating func useRoomFromCheckIn(_ told: Account, now: Date = Clock.now) {
        let today = TradingDay(now)
        let latest = Taken(day: today, account: told)
        open(today)
        // Reading the check-in again says nothing new. Taking the morning's room twice would erase the day's losses.
        guard taken != latest else { return }
        taken = latest
        if let known = account(named: told.name) {
            if known.room(on: today) != told.room { update(known.id) { $0.type(room: told.room, now: now) } }
        } else {
            accounts.append(PropAccount(name: told.name, told: told.room, now: now))
        }
    }

    /// Undoes a trade on its account, once the trade is off it. A balance typed since already says what is left.
    mutating func takeBack(_ trade: Trade) {
        guard let index = accounts.firstIndex(where: { $0.id == trade.account }) else { return }
        let typedAt = accounts[index].typedAt
        guard typedAt < trade.at else { return }
        let own = trades.filter { $0.account == trade.account && $0.at > typedAt }
        accounts[index].undo(trade.result, dip: own.low - own.net)
    }
}

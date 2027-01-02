import Foundation
import Observation
import UIKit

/// Accounts, trades and closed days, kept in one file on this iPhone. Only `Sync` sends any of it, once the trader
/// signs in.
@Observable
final class Ledger {
    struct Book: Codable, Equatable {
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

        /// Undoes a trade on its account, once the trade is off it. A balance typed since already says what is left.
        mutating func takeBack(_ trade: Trade) {
            guard let index = accounts.firstIndex(where: { $0.id == trade.account }) else { return }
            let typedAt = accounts[index].typedAt
            guard typedAt < trade.at else { return }
            let own = trades.filter { $0.account == trade.account && $0.at > typedAt }
            accounts[index].undo(trade.result, dip: own.low - own.net)
        }
    }

    struct Taken: Codable, Equatable {
        var day: TradingDay
        var account: Account
    }

    private(set) var book: Book
    /// The last change did not reach the phone's storage.
    private(set) var saveFailed = false
    /// There was no book to open, or this version couldn't read it. An empty book then says nothing about what was
    /// deleted.
    @ObservationIgnored private(set) var hasNoReadableBook = true
    @ObservationIgnored private let file: SavedFile?

    /// The journal is there but couldn't be opened, so an empty book is not what the trader wrote.
    var isLocked: Bool { file?.isLocked ?? false }

    /// The build of the app, such as "4". Every update has a new one.
    @ObservationIgnored private let build: String

    init(file: URL? = Ledger.home, build: String = Ledger.appBuild) {
        self.file = file.map { SavedFile($0) }
        self.build = build
        book = Book()
        load()
    }

    private func load() {
        guard let file, let data = file.read() else { return }
        file.keepCopy(before: build)
        do {
            book = try JSONDecoder().decode(Book.self, from: data)
            hasNoReadableBook = false
        } catch {
            // Never write over a book this version cannot read.
            file.setAside()
        }
    }

    static var appBuild: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0" }

    static var home: URL { URL.applicationSupportDirectory.appending(path: "ledger.json") }

    func change(_ edit: (inout Book) -> Void) {
        var next = book
        edit(&next)
        guard next != book else { return }
        book = next
        save()
    }

    func save() {
        guard let file else { return }
        do {
            try file.write(JSONEncoder().encode(book))
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    func erase() {
        book = Book()
        saveFailed = false
        guard let file else { return }
        file.erase()
        // Fails when there never was a chart, and then there is nothing to delete.
        try? FileManager.default.removeItem(at: chartFolder(beside: file))
    }

    private func chartFolder(beside file: SavedFile) -> URL {
        file.url.deletingLastPathComponent().appending(path: "ledger-charts")
    }

    // MARK: Charts

    private func chartFile(_ id: UUID) -> URL? {
        file.map { chartFolder(beside: $0).appending(path: "\(id.uuidString).jpg") }
    }

    func chart(_ id: UUID) -> UIImage? { chartFile(id).flatMap { UIImage(contentsOfFile: $0.path) } }

    /// Keeps a smaller copy of a chart picture. False when it could not be read or written.
    func keep(chart data: Data?, for id: UUID) -> Bool {
        guard let data, let image = UIImage(data: data), let url = chartFile(id) else { return false }
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try small.jpegData(compressionQuality: 0.8)?.write(to: url, options: .atomic)
        } catch { return false }
        change { book in
            if let i = book.trades.firstIndex(where: { $0.id == id }) { book.trades[i].hasChart = true }
        }
        return true
    }

    // MARK: Days

    /// Move every account on to today's trading day.
    func open(_ day: TradingDay = TradingDay()) {
        if isLocked, book == Book() { load() }
        change { book in
            for i in book.accounts.indices { book.accounts[i].roll(to: day) }
            if let hold = book.hold, hold.day != day { book.hold = nil }
            if let removed = book.removedAccount, removed.day < day { book.removedAccount = nil }
        }
    }

    func trades(on day: TradingDay) -> [Trade] { book.trades.filter { $0.day == day } }
    func closing(_ day: TradingDay) -> Closing? { book.closings.first { $0.day == day } }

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
        (book.closings + [book.reopened].compactMap { $0 }).filter { $0.day < day }.max { $0.day < $1.day }.flatMap {
            $0.note.isEmpty ? nil : ($0.day, $0.note)
        }
    }

    // MARK: Changes

    /// I chose to stop. A trade after this is told apart by the count.
    func stopForToday(_ day: TradingDay) {
        let count = trades(on: day).count
        change { book in
            book.hold = nil
            book.doneDay = day
            book.doneCount = count
        }
    }

    /// The walk is over, or I chose to go on without it.
    func endHold() {
        change { $0.hold = nil }
    }

    /// The week's one thing to change, in place of what I wrote for that week before.
    func keep(_ note: WeekNote) {
        change { book in
            book.weeks.removeAll { $0.week == note.week }
            book.weeks.append(note)
        }
    }

    func account(named name: String) -> PropAccount? { book.accounts.first { $0.name == name } }
    func account(_ id: UUID?) -> PropAccount? { book.accounts.first { $0.id == id } }

    func add(_ trade: Trade, promise: CheckIn.Promise?, now: Date = Clock.now) {
        open(trade.day)
        change { book in
            // A trade after the close opens the day again. What was written comes back at the next close.
            if let i = book.closings.firstIndex(where: { $0.day == trade.day }) {
                book.reopened = book.closings.remove(at: i)
            }
            book.trades.append(trade)
            if let i = book.accounts.firstIndex(where: { $0.id == trade.account }) {
                book.accounts[i].traded(trade.result)
            }
        }
        guard trade.lost else { return }
        let reason: Hold.Reason? =
            lossesInARow(on: trade.day) >= 2 ? .twoLosses : trade.want == .moneyBack ? .moneyBack : nil
        guard let reason else { return }
        // A day their own promise already ended stays ended.
        if let hold = book.hold, hold.day == trade.day, hold.signed, hold.promise == .stopForDay { return }
        // They signed that two losses end the day. Wanting the money back after one only brings the walk.
        let kept = reason == .moneyBack && promise == .stopForDay ? .walkAway : promise ?? .walkAway
        change {
            $0.hold = Hold(
                day: trade.day,
                promise: kept,
                reason: reason,
                signed: promise != nil,
                until: now.addingTimeInterval(Double(CheckIn.walkMinutes) * 60)
            )
        }
    }

    func write(note: String, on trade: UUID) {
        edit(trade) { $0.note = note.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    func write(details: TradeDetails, on trade: UUID) {
        edit(trade) { $0.details = details.isEmpty ? nil : details }
    }

    /// Nil says it was a trade of none of my strategies.
    func link(_ trade: UUID, to strategy: UUID?) {
        edit(trade) { $0.strategy = strategy }
    }

    private func edit(_ trade: UUID, _ edit: (inout Trade) -> Void) {
        change { book in
            guard let index = book.trades.firstIndex(where: { $0.id == trade }) else { return }
            edit(&book.trades[index])
        }
    }

    /// Takes a trade back out, and out of its account unless the balance was typed since.
    func remove(_ trade: Trade) {
        if let chart = chartFile(trade.id) { try? FileManager.default.removeItem(at: chart) }
        change { book in
            book.trades.removeAll { $0.id == trade.id }
            book.takeBack(trade)
            let left = book.trades.filter { $0.day == trade.day }
            // The reason for the walk may have been the mistake.
            if let hold = book.hold, hold.day == trade.day {
                let two = zip(left, left.dropFirst()).contains { $0.lost && $1.lost }
                if hold.reason == .twoLosses ? !two : !left.contains(where: { $0.want == .moneyBack }) {
                    book.hold = nil
                }
            }
            if let closed = book.reopened, closed.day == trade.day, left.count <= closed.count ?? 0 {
                book.closings.append(closed)
                book.reopened = nil
            }
            for i in book.closings.indices where book.closings[i].day == trade.day && book.closings[i].stop != nil {
                book.closings[i].logged = Closing.broken(left, stop: book.closings[i].stop)
            }
        }
    }

    func update(_ account: UUID, _ edit: (inout PropAccount) -> Void) {
        change { book in
            if let i = book.accounts.firstIndex(where: { $0.id == account }) { edit(&book.accounts[i]) }
        }
    }

    func add(_ account: PropAccount) {
        change { $0.accounts.append(account) }
    }

    /// Accounts go by their names, so a second one with the same name becomes "Apex 50K #2".
    func freeName(like name: String) -> String {
        guard account(named: name) != nil else { return name }
        var number = 2
        while account(named: "\(name) #\(number)") != nil { number += 1 }
        return "\(name) #\(number)"
    }

    /// The balance the firm shows now. `closed` when it is the day's last one.
    func type(balance: Int, for id: UUID, closed: Bool, checkIn: CheckIn) {
        guard let account = account(id) else { return }
        // The signed check-in, or a trade today, already said what this account had. Any extra drop is from today.
        let isFromCheckIn = checkIn.signedAt != nil && checkIn.account?.name == account.name
        let wasTradedToday = trades(on: checkIn.day).contains { $0.account == id }
        update(id) { $0.type(balance: balance, closed: closed, counts: isFromCheckIn || wasTradedToday) }
    }

    /// Gives an account a new name everywhere the journal mentions it.
    /// Fees and payouts point to their account by name, so they have to move with it.
    func renameAccount(_ id: UUID, to newName: String) {
        guard let oldName = account(id)?.name else { return }
        change { book in
            for i in book.accounts.indices where book.accounts[i].id == id {
                book.accounts[i].name = newName
            }
            for i in book.money.indices where book.money[i].account == oldName {
                book.money[i].account = newName
            }
            if book.taken?.account.name == oldName {
                book.taken?.account.name = newName
            }
        }
    }

    /// Takes an account off the list. Its trades stay, and it can be brought back until the next session.
    func remove(account id: UUID) {
        change { book in
            guard let i = book.accounts.firstIndex(where: { $0.id == id }) else { return }
            book.removedAccount = book.accounts.remove(at: i)
        }
    }

    /// The account that can still be brought back. Nil once another one has its name.
    var returnableAccount: PropAccount? {
        book.removedAccount.flatMap { account(named: $0.name) == nil ? $0 : nil }
    }

    /// Puts it back as it was. Its trades still know it, because it keeps its id.
    func bringBackAccount() {
        guard let account = returnableAccount else { return }
        change { book in
            book.accounts.append(account)
            book.removedAccount = nil
        }
    }

    func close(_ closing: Closing) {
        change { book in
            book.closings.removeAll { $0.day == closing.day }
            book.closings.append(closing)
            if book.reopened?.day == closing.day { book.reopened = nil }
            book.hold = nil
        }
    }

    func add(_ money: Money) {
        change { book in
            book.money.append(money)
            if money.kind == .payout, let i = book.accounts.firstIndex(where: { $0.name == money.account }) {
                book.accounts[i].paidOut(money.amount)
            }
        }
    }

    func remove(_ money: Money) {
        change { book in
            book.money.removeAll { $0.id == money.id }
            if money.kind == .payout, let i = book.accounts.firstIndex(where: { $0.name == money.account }) {
                book.accounts[i].traded(money.amount)
            }
        }
    }

    /// The check-in asks for one account and its room. Keep both sides saying the same number.
    func useRoomFromCheckIn(_ told: Account, now: Date = Clock.now) {
        let today = TradingDay(now)
        let taken = Taken(day: today, account: told)
        open(today)
        // Reading the check-in again says nothing new. Taking the morning's room twice would erase the day's losses.
        guard book.taken != taken else { return }
        change { $0.taken = taken }
        if let known = account(named: told.name) {
            if known.room(on: today) != told.room { update(known.id) { $0.type(room: told.room, now: now) } }
        } else {
            change { $0.accounts.append(PropAccount(name: told.name, told: told.room, now: now)) }
        }
    }

    /// Accounts the check-in can fill in, the last one used first.
    func rooms(on day: TradingDay, last: String?) -> [Account] {
        book.accounts.compactMap { account in
            guard !account.failed, let room = account.room(on: day), room > 0 else { return nil }
            return Account(name: account.name, room: room)
        }
        .sorted { a, b in a.name == last && b.name != last }
    }
}

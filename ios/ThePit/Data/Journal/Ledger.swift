import Foundation
import Observation

/// Accounts, trades and closed days, kept in one file on this iPhone. Only `Sync` sends any of it, once the trader
/// signs in.
@MainActor @Observable
final class Ledger {
    typealias Book = LedgerBook

    private(set) var book: Book
    /// The last change did not reach the phone's storage.
    private(set) var saveFailed = false
    /// There was no book to open, or this version couldn't read it. An empty book then says nothing about what was
    /// deleted.
    @ObservationIgnored private(set) var hasNoReadableBook = true
    @ObservationIgnored private let file: SavedFile?
    /// Pictures of charts, which are never sent anywhere.
    @ObservationIgnored let charts: ChartFiles?

    /// The journal is there but couldn't be opened, so an empty book is not what the trader wrote.
    var isLocked: Bool { file?.isLocked ?? false }

    /// The build of the app, such as "4". Every update has a new one.
    @ObservationIgnored private let build: String

    init(file: URL? = Ledger.home, build: String = Ledger.appBuild) {
        self.file = file.map { SavedFile($0) }
        charts = file.map { ChartFiles(beside: $0) }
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

    nonisolated static var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    nonisolated static var home: URL { URL.applicationSupportDirectory.appending(path: "ledger.json") }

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
        charts?.removeAll()
    }

    // MARK: Reading

    func trades(on day: TradingDay) -> [Trade] { book.trades(on: day) }
    func closing(_ day: TradingDay) -> Closing? { book.closing(day) }
    func lossesInARow(on day: TradingDay) -> Int { book.lossesInARow(on: day) }
    func minutesAway(on day: TradingDay) -> Int? { book.minutesAway(on: day) }
    func noteForToday(_ day: TradingDay) -> (day: TradingDay, note: String)? { book.noteForToday(day) }
    func account(named name: String) -> PropAccount? { book.account(named: name) }
    func account(_ id: UUID?) -> PropAccount? { book.account(id) }
    func freeName(like name: String) -> String { book.freeName(like: name) }
    func rooms(on day: TradingDay, last: String?) -> [Account] { book.rooms(on: day, last: last) }
    var returnableAccount: PropAccount? { book.returnableAccount }

    // MARK: Changes

    // What each one does to the rest of the journal is in `LedgerBook`. Here it is saved.

    /// Moves every account on to today's trading day.
    func open(_ day: TradingDay = TradingDay()) {
        if isLocked, book == Book() { load() }
        change { $0.open(day) }
    }

    func stopForToday(_ day: TradingDay) { change { $0.stopForToday(day) } }
    func endHold() { change { $0.endHold() } }
    func keep(_ note: WeekNote) { change { $0.keep(note) } }
    func close(_ closing: Closing) { change { $0.close(closing) } }

    func add(_ trade: Trade, promise: CheckIn.Promise?, now: Date = Clock.now) {
        open(trade.day)
        change { $0.add(trade, promise: promise, now: now) }
    }

    func write(note: String, on trade: UUID) { change { $0.write(note: note, on: trade) } }
    func write(details: TradeDetails, on trade: UUID) { change { $0.write(details: details, on: trade) } }
    func link(_ trade: UUID, to strategy: UUID?) { change { $0.link(trade, to: strategy) } }

    func move(_ trades: [Trade], to account: UUID?) {
        change { book in
            for trade in trades { book.move(trade.id, to: account) }
        }
    }

    func remove(_ trade: Trade) {
        charts?.remove(trade.id)
        change { $0.remove(trade) }
    }

    func add(_ account: PropAccount) { change { $0.add(account) } }
    func update(_ account: UUID, _ edit: (inout PropAccount) -> Void) { change { $0.update(account, edit) } }
    func renameAccount(_ id: UUID, to newName: String) { change { $0.renameAccount(id, to: newName) } }
    func remove(account id: UUID) { change { $0.remove(account: id) } }
    func bringBackAccount() { change { $0.bringBackAccount() } }

    func type(balance: Int, for account: UUID, closed: Bool, checkIn: CheckIn) {
        change { $0.type(balance: balance, for: account, closed: closed, checkIn: checkIn) }
    }

    func useRoomFromCheckIn(_ told: Account, now: Date = Clock.now) {
        open(TradingDay(now))
        change { $0.useRoomFromCheckIn(told, now: now) }
    }

    func add(_ money: Money) { change { $0.add(money) } }
    func remove(_ money: Money) { change { $0.remove(money) } }
}

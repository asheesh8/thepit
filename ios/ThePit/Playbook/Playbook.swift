import Foundation
import Observation

/// Strategies, tests and write-ups, kept in their own file on this iPhone.
@Observable
final class Playbook {
    /// What the last run of tests was set to.
    struct Desk: Codable, Equatable {
        var market: String
        var side = Trade.Side.long
        var risk: Int
    }

    struct Book: Codable, Equatable {
        var strategies: [Strategy] = []
        var tests: [TestTrade] = []
        var writeUps: [WriteUp] = []
        var desks: [UUID: Desk]?
        /// What this phone and the account last agreed on.
        var agreed: Agreed?
    }

    private(set) var book: Book
    /// The last change did not reach the phone's storage.
    private(set) var saveFailed = false
    /// Called after the trader changes something, so it can be sent.
    @ObservationIgnored var changed: () -> Void = {}
    /// The file is there but couldn't be opened. Nothing is changed, saved or sent then, so it can't be written over.
    private(set) var isLocked = false
    @ObservationIgnored private let file: URL?
    @ObservationIgnored var asked: Date?

    init(file: URL? = Playbook.home) {
        self.file = file
        book = Book()
        guard let file else { return }
        switch SavedFile.read(file) {
        case .missing:
            break // First launch. An empty book is right.
        case .locked:
            isLocked = true
        case .found(let data):
            read(data, from: file)
        }
    }

    private func read(_ data: Data, from file: URL) {
        if let read = try? JSONDecoder().decode(Book.self, from: data) {
            book = read
        } else {
            // Never write over a book this version cannot read.
            try? FileManager.default.copyItem(at: file, to: file.deletingPathExtension().appendingPathExtension("unread-\(Int(Date.now.timeIntervalSince1970)).json"))
        }
    }

    static var home: URL { URL.applicationSupportDirectory.appending(path: "playbook.json") }

    func change(_ edit: (inout Book) -> Void) {
        let before = book
        keep(edit)
        if book != before { changed() }
    }

    /// The same, for what came from the account.
    func keep(_ edit: (inout Book) -> Void) {
        var next = book
        edit(&next)
        guard next != book else { return }
        guard !isLocked else {
            saveFailed = true
            return
        }
        book = next
        save()
    }

    func save() {
        guard let file, !isLocked else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(book).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    func erase() {
        book = Book()
        isLocked = false
        saveFailed = false
        asked = nil
        guard let file else { return }
        // Also the copies kept when a book could not be read.
        let folder = file.deletingLastPathComponent(), stem = file.deletingPathExtension().lastPathComponent
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(stem) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    // MARK: Reading

    func strategy(_ id: UUID?) -> Strategy? { book.strategies.first { $0.id == id } }
    /// Newest first.
    func tests(of id: UUID) -> [TestTrade] { book.tests.filter { $0.strategy == id }.sorted { $0.at > $1.at } }
    /// Newest first.
    func writeUps(of id: UUID) -> [WriteUp] { book.writeUps.filter { $0.strategy == id }.sorted { $0.at > $1.at } }

    /// The tests made since the last write-up, or all of them.
    func fresh(_ id: UUID) -> [TestTrade] {
        let all = tests(of: id)
        guard let last = writeUps(of: id).first else { return all }
        let new = all.filter { $0.at > last.at }
        return new.isEmpty ? all : new
    }

    /// The setups the check-in can offer, the last one waited for first.
    func picks(_ signed: [CheckIn]) -> [CheckIn.Own] {
        func used(_ strategy: Strategy) -> Date {
            max(signed.last { $0.own?.id == strategy.id }?.signedAt ?? .distantPast, strategy.at)
        }
        return book.strategies.sorted { used($0) > used($1) }.map { CheckIn.Own(id: $0.id, name: $0.name) }
    }

    // MARK: Changing

    /// Writes it over the old one, or adds it.
    func put(_ strategy: Strategy) {
        change { book in
            if let i = book.strategies.firstIndex(where: { $0.id == strategy.id }) { book.strategies[i] = strategy } else { book.strategies.append(strategy) }
        }
    }

    func edit(_ id: UUID, _ edit: (inout Strategy) -> Void) {
        guard var strategy = strategy(id) else { return }
        edit(&strategy)
        put(strategy)
    }

    /// Its tests and write-ups go with it. Real trades stay in the journal.
    func remove(strategy id: UUID) {
        change { book in
            book.strategies.removeAll { $0.id == id }
            book.tests.removeAll { $0.strategy == id }
            book.writeUps.removeAll { $0.strategy == id }
            book.desks?[id] = nil
        }
    }

    /// Someone's shared strategy, as this trader's own and private.
    func copy(_ other: Strategy) -> Strategy {
        var mine = Strategy(name: other.name, words: other.words, copiedFrom: other.id)
        var number = 2
        while book.strategies.contains(where: { $0.name == mine.name }) { mine.name = "\(other.name) \(number)"; number += 1 }
        put(mine)
        return mine
    }

    /// One tap in a run of tests. `multiple` is in R.
    func log(_ multiple: Double, for id: UUID) {
        guard let desk = book.desks?[id] else { return }
        log(dollars: multiple * Double(desk.risk), for: id)
    }

    func log(dollars: Double, for id: UUID) {
        guard let desk = book.desks?[id] else { return }
        change { $0.tests.append(TestTrade(strategy: id, side: desk.side, market: desk.market, result: dollars, risk: Double(desk.risk))) }
    }

    func set(desk: Desk, for id: UUID) { keep { $0.desks = ($0.desks ?? [:]).merging([id: desk]) { $1 } } }

    func edit(test id: UUID, _ edit: (inout TestTrade) -> Void) {
        change { book in if let i = book.tests.firstIndex(where: { $0.id == id }) { edit(&book.tests[i]) } }
    }

    func remove(test id: UUID) { change { $0.tests.removeAll { $0.id == id } } }

    func put(_ writeUp: WriteUp) {
        change { book in
            if let i = book.writeUps.firstIndex(where: { $0.id == writeUp.id }) { book.writeUps[i] = writeUp } else { book.writeUps.append(writeUp) }
        }
    }

    func remove(writeUp id: UUID) { change { $0.writeUps.removeAll { $0.id == id } } }
}

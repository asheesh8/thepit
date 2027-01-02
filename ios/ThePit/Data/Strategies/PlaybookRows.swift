import Foundation

/// One value in a row of ThePit's database.
enum Cell: Codable, Equatable {
    case none
    case yes(Bool)
    case number(Double)
    case text(String)

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .none
        } else if let yes = try? value.decode(Bool.self) {
            self = .yes(yes)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let text = try? value.decode(String.self) {
            self = .text(text)
        }
        // A list or an object, which nothing here reads.
        else {
            self = .none
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .none: try container.encodeNil()
        case .yes(let yes): try container.encode(yes)
        case .number(let number): try container.encode(number)
        case .text(let text): try container.encode(text)
        }
    }

    var text: String { if case .text(let text) = self { text } else { "" } }
    var number: Double? { if case .number(let number) = self { number } else { nil } }
    var yes: Bool { self == .yes(true) }
    var id: UUID? { UUID(uuidString: text) }
    static func id(_ id: UUID?) -> Cell { id.map { .text($0.key) } ?? .none }
}

/// One row, by the database's own column names. This is also how rows are kept on the phone, so it stays a plain list.
typealias Cells = [String: Cell]

/// The columns this phone reads and writes, besides a strategy's own lines.
enum Column: String {
    case id
    case owner = "user_id"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case isPublic = "is_public"
    // Strategies
    case name
    case copiedFrom = "source_strategy_id"
    // Tests
    case strategy = "strategy_id"
    case market = "symbol"
    case side = "direction"
    case result = "pnl"
    case risk = "risk_amount"
    case note = "reflection"
    case kindOfTrade = "trade_context"
    // Write-ups
    case title
    case body
    case tests = "sample_size"
    case lesson
    case next = "next_follow_through"
    case done = "completed_follow_through"
}

extension Cells {
    /// A column that isn't there reads as empty, so an answer with one missing can't crash the app.
    subscript(column: Column) -> Cell {
        get { self[column.rawValue] ?? .none }
        set { self[column.rawValue] = newValue }
    }

    subscript(line line: Strategy.Line) -> Cell {
        get { self[line.rawValue] ?? .none }
        set { self[line.rawValue] = newValue }
    }

    init(_ cells: [Column: Cell]) {
        self = Cells(uniqueKeysWithValues: cells.map { ($0.key.rawValue, $0.value) })
    }
}

enum Table: String, Codable, CaseIterable, CodingKeyRepresentable {
    // In this order: tests and write-ups name their strategy.
    case strategies
    case entries
    case backtest_reflections

    /// What the phone and the website both write. Everything else in a row is left alone.
    var columns: [String] {
        switch self {
        case .strategies: names([.name, .isPublic]) + Strategy.Line.allCases.map(\.rawValue)
        case .entries: names([.strategy, .market, .side, .result, .risk, .note, .isPublic])
        case .backtest_reflections: names([.strategy, .title, .body, .tests, .lesson, .next, .done, .isPublic])
        }
    }

    var filter: String { self == .entries ? "&trade_context=eq.backtest" : "" }

    private func names(_ columns: [Column]) -> [String] { columns.map(\.rawValue) }
}

extension Playbook {
    struct Agreed: Codable, Equatable {
        var user: UUID
        var rows: [Table: [UUID: Cells]] = [:]
        /// Written on this phone, so deleting everything takes them out of the account too.
        var madeHere: Set<UUID> = []
    }

    /// Each row as it stands on both sides: the phone's `mine`, the website's `theirs`, and `base`, what they last
    /// agreed on. A column changed on one side wins over one that wasn't. Changed on both, the phone's words stay.
    /// Something written beats something deleted.
    static func settle(base: Cells?, mine: Cells?, theirs: Cells?) -> Cells? {
        if mine == theirs { return mine }
        guard let base else {
            guard let mine, let theirs else { return mine ?? theirs }
            return theirs.merging(mine) { there, here in here == .none || here == .text("") ? there : here }
        }
        guard let mine else { return theirs == base ? nil : theirs }
        guard let theirs else { return mine == base ? nil : mine }
        return Cells(
            uniqueKeysWithValues: mine.map { column, here in
                (column, here == base[column] ? theirs[column] ?? here : here)
            }
        )
    }

    // MARK: Rows

    static func rows(_ book: Book) -> [Table: [UUID: Cells]] {
        [
            .strategies: Dictionary(book.strategies.map { ($0.id, cells($0)) }) { $1 },
            .entries: Dictionary(book.tests.map { ($0.id, cells($0)) }) { $1 },
            .backtest_reflections: Dictionary(book.writeUps.map { ($0.id, cells($0)) }) { $1 },
        ]
    }

    private static func cells(_ strategy: Strategy) -> Cells {
        var cells = Cells([.name: .text(strategy.name), .isPublic: .yes(strategy.shared)])
        for line in Strategy.Line.allCases { cells[line: line] = .text(strategy.words[line] ?? "") }
        return cells
    }

    private static func cells(_ test: TestTrade) -> Cells {
        Cells([
            .strategy: .id(test.strategy),
            .market: .text(test.market),
            .side: .text(test.side.rawValue),
            .result: test.result.map(Cell.number) ?? .none,
            .risk: test.risk.map(Cell.number) ?? .none,
            .note: .text(test.note),
            .isPublic: .yes(test.shared),
        ])
    }

    private static func cells(_ writeUp: WriteUp) -> Cells {
        Cells([
            .strategy: .id(writeUp.strategy),
            .title: .text(writeUp.title),
            .body: .text(writeUp.body),
            .tests: writeUp.tests.map { .number(Double($0)) } ?? .none,
            .lesson: .text(writeUp.lesson),
            .next: .text(writeUp.next),
            .done: .yes(writeUp.done),
            .isPublic: .yes(writeUp.shared),
        ])
    }

    /// Puts a row into the book. Nil takes it out.
    static func put(_ cells: Cells?, _ id: UUID, _ table: Table, at: Date?, from: UUID?, in book: inout Book) {
        switch table {
        case .strategies:
            replace(id, in: &book.strategies) { old in
                guard let cells else { return nil }
                return strategy(cells, over: old ?? Strategy(id: id, copiedFrom: from, at: at ?? Clock.now))
            }
            if cells == nil { book.desks?[id] = nil }
        case .entries:
            replace(id, in: &book.tests) { old in
                guard let cells else { return nil }
                return test(cells, over: old ?? TestTrade(id: id, at: at ?? Clock.now))
            }
        case .backtest_reflections:
            replace(id, in: &book.writeUps) { old in
                guard let cells, let strategy = cells[.strategy].id else { return nil }
                var new = writeUp(cells, over: old ?? WriteUp(id: id, strategy: strategy, at: at ?? Clock.now))
                new.strategy = strategy
                return new
            }
        }
    }

    private static func replace<Item: Identifiable>(
        _ id: UUID,
        in list: inout [Item],
        with make: (Item?) -> Item?
    ) where Item.ID == UUID {
        let index = list.firstIndex { $0.id == id }
        let new = make(index.map { list[$0] })
        switch (index, new) {
        case (let index?, let new?): list[index] = new
        case (let index?, nil): list.remove(at: index)
        case (nil, let new?): list.append(new)
        case (nil, nil): break
        }
    }

    private static func strategy(_ cells: Cells, over old: Strategy) -> Strategy {
        var new = old
        new.name = cells[.name].text
        new.shared = cells[.isPublic].yes
        new.words = [:]
        for line in Strategy.Line.allCases where !cells[line: line].text.isEmpty {
            new.words[line] = cells[line: line].text
        }
        return new
    }

    private static func test(_ cells: Cells, over old: TestTrade) -> TestTrade {
        var new = old
        new.strategy = cells[.strategy].id
        new.market = cells[.market].text
        new.side = Trade.Side(rawValue: cells[.side].text) ?? .long
        new.result = cells[.result].number
        new.risk = cells[.risk].number
        new.note = cells[.note].text
        new.shared = cells[.isPublic].yes
        return new
    }

    private static func writeUp(_ cells: Cells, over old: WriteUp) -> WriteUp {
        var new = old
        new.title = cells[.title].text
        new.body = cells[.body].text
        new.tests = cells[.tests].number.map { Int($0) }
        new.lesson = cells[.lesson].text
        new.next = cells[.next].text
        new.done = cells[.done].yes
        new.shared = cells[.isPublic].yes
        return new
    }
}

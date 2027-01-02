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

typealias Cells = [String: Cell]

enum Table: String, Codable, CaseIterable, CodingKeyRepresentable {
    // In this order: tests and write-ups name their strategy.
    case strategies, entries, backtest_reflections

    /// What the phone and the website both write. Everything else in a row is left alone.
    var columns: [String] {
        switch self {
        case .strategies: ["name", "is_public"] + Strategy.Line.allCases.map(\.rawValue)
        case .entries: ["strategy_id", "symbol", "direction", "pnl", "risk_amount", "reflection", "is_public"]
        case .backtest_reflections:
            [
                "strategy_id", "title", "body", "sample_size", "lesson", "next_follow_through",
                "completed_follow_through", "is_public",
            ]
        }
    }
    var filter: String { self == .entries ? "&trade_context=eq.backtest" : "" }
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
        var rows: [Table: [UUID: Cells]] = [:]
        rows[.strategies] = Dictionary(
            book.strategies.map { s in
                (
                    s.id,
                    Cells(uniqueKeysWithValues: Strategy.Line.allCases.map { ($0.rawValue, .text(s.words[$0] ?? "")) })
                        .merging(["name": .text(s.name), "is_public": .yes(s.shared)]) { $1 }
                )
            }
        ) { $1 }
        rows[.entries] = Dictionary(
            book.tests.map { t in
                (
                    t.id,
                    [
                        "strategy_id": .id(t.strategy), "symbol": .text(t.market), "direction": .text(t.side.rawValue),
                        "pnl": t.result.map(Cell.number) ?? .none,
                        "risk_amount": t.risk.map(Cell.number) ?? .none, "reflection": .text(t.note),
                        "is_public": .yes(t.shared),
                    ]
                )
            }
        ) { $1 }
        rows[.backtest_reflections] = Dictionary(
            book.writeUps.map { w in
                (
                    w.id,
                    [
                        "strategy_id": .id(w.strategy), "title": .text(w.title), "body": .text(w.body),
                        "sample_size": w.tests.map { .number(Double($0)) } ?? .none,
                        "lesson": .text(w.lesson), "next_follow_through": .text(w.next),
                        "completed_follow_through": .yes(w.done), "is_public": .yes(w.shared),
                    ]
                )
            }
        ) { $1 }
        return rows
    }

    /// Puts a row into the book. Nil takes it out.
    private static func put(_ cells: Cells?, _ id: UUID, _ table: Table, at: Date?, from: UUID?, in book: inout Book) {
        func replace<T: Identifiable>(_ list: inout [T], _ make: (T?) -> T?) where T.ID == UUID {
            let i = list.firstIndex { $0.id == id }
            let new = make(i.map { list[$0] })
            if let i { if let new { list[i] = new } else { list.remove(at: i) } } else if let new { list.append(new) }
        }
        switch table {
        case .strategies:
            replace(&book.strategies) { old in
                guard let cells else { return nil }
                var new = old ?? Strategy(id: id, copiedFrom: from, at: at ?? Clock.now)
                new.name = cells["name"]!.text
                new.shared = cells["is_public"]!.yes
                new.words = Dictionary(
                    uniqueKeysWithValues: Strategy.Line.allCases.compactMap { line in
                        let text = cells[line.rawValue]!.text
                        return text.isEmpty ? nil : (line, text)
                    }
                )
                return new
            }
            if cells == nil { book.desks?[id] = nil }
        case .entries:
            replace(&book.tests) { old in
                guard let cells else { return nil }
                var new = old ?? TestTrade(id: id, at: at ?? Clock.now)
                new.strategy = cells["strategy_id"]!.id
                new.market = cells["symbol"]!.text
                new.side = Trade.Side(rawValue: cells["direction"]!.text) ?? .long
                new.result = cells["pnl"]!.number
                new.risk = cells["risk_amount"]!.number
                new.note = cells["reflection"]!.text
                new.shared = cells["is_public"]!.yes
                return new
            }
        case .backtest_reflections:
            replace(&book.writeUps) { old in
                guard let cells, let strategy = cells["strategy_id"]!.id else { return nil }
                var new = old ?? WriteUp(id: id, strategy: strategy, at: at ?? Clock.now)
                new.strategy = strategy
                new.title = cells["title"]!.text
                new.body = cells["body"]!.text
                new.tests = cells["sample_size"]!.number.map { Int($0) }
                new.lesson = cells["lesson"]!.text
                new.next = cells["next_follow_through"]!.text
                new.done = cells["completed_follow_through"]!.yes
                new.shared = cells["is_public"]!.yes
                return new
            }
        }
    }
}

extension Playbook: Companion {
    private static let page = 1000

    /// A column list and a date, for reading.
    private struct Row: Decodable {
        var id: UUID, at: Date?, from: UUID?, cells: Cells
    }

    private static func read(_ table: Table, _ data: Data) throws -> [Row] {
        guard let rows = try? JSONDecoder().decode([Cells].self, from: data) else { throw Server.Failure.broken(200) }
        return rows.compactMap { row in
            guard let id = row["id"]?.id else { return nil }
            return Row(
                id: id,
                at: date(row["created_at"]?.text ?? ""),
                from: row["source_strategy_id"]?.id,
                cells: Cells(uniqueKeysWithValues: table.columns.map { ($0, row[$0] ?? .none) })
            )
        }
    }

    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }

    private static func everything(_ table: Table, _ trader: Trader) async throws -> [UUID: Row] {
        var all: [UUID: Row] = [:]
        var offset = 0
        let columns = (["id", "created_at"] + table.columns + (table == .strategies ? ["source_strategy_id"] : []))
            .joined(separator: ",")
        while true {
            let rows = try read(
                table,
                await trader.ask(
                    "rest/v1/\(table.rawValue)?select=\(columns)&user_id=eq.\(trader.id.key)\(table.filter)&order=id&limit=\(page)&offset=\(offset)"
                )
            )
            for row in rows { all[row.id] = row }
            if rows.count < page { return all }
            offset += page
        }
    }

    private func waiting(_ user: UUID) -> Bool {
        guard let agreed = book.agreed, agreed.user == user else { return true }
        let rows = Self.rows(book)
        return Table.allCases.contains { rows[$0] ?? [:] != agreed.rows[$0] ?? [:] }
    }

    /// Runs after every write anywhere in the app, so it only asks the server when something here changed, or after a
    /// while.
    @MainActor func sync(_ trader: Trader) async throws {
        // An empty book would look like everything was deleted.
        guard !isLocked else { return }
        for _ in 0..<5 {
            let stale = asked.map { Date.now.timeIntervalSince($0) > 120 } ?? true
            guard stale || waiting(trader.id) else { return }
            try await round(trader)
            asked = .now
        }
    }

    @MainActor private func round(_ trader: Trader) async throws {
        let mine = Self.rows(book)
        let before = book
        var agreed = book.agreed.flatMap { $0.user == trader.id ? $0 : nil } ?? Agreed(user: trader.id)
        var gone: [(Table, [UUID])] = []
        var settled: [Table: [UUID: Cells?]] = [:]
        var theirs: [Table: [UUID: Row]] = [:]
        for table in Table.allCases { theirs[table] = try await Self.everything(table, trader) }

        for table in Table.allCases {
            let here = mine[table] ?? [:]
            let there = theirs[table]!
            let base = agreed.rows[table] ?? [:]
            var new: [UUID] = []
            var deleted: [UUID] = []
            for id in Set(here.keys).union(there.keys).union(base.keys) {
                var result = Self.settle(base: base[id], mine: here[id], theirs: there[id]?.cells)
                // The website drops a strategy's write-ups with it, and unlinks its tests.
                if table != .strategies, let strategy = result?["strategy_id"]?.id,
                    settled[.strategies]?[strategy] ?? nil == nil
                {
                    if table == .entries { result?["strategy_id"] = Cell.none } else { result = nil }
                }
                settled[table, default: [:]][id] = .some(result)
                switch (result, there[id]?.cells) {
                case (nil, nil): break
                case (nil, _?): deleted.append(id)
                case (_?, nil): new.append(id)
                case (let result?, let old?):
                    let changes = result.filter { $0.value != old[$0.key] }
                    if !changes.isEmpty {
                        try await write(
                            changes.merging(stamp) { $1 },
                            "PATCH",
                            "\(table.rawValue)?id=eq.\(id.key)",
                            trader
                        )
                    }
                }
            }
            for start in stride(from: 0, to: new.count, by: 500) {
                let ids = new[start..<min(start + 500, new.count)]
                try await add(ids.map { id in row(id, settled[table]![id]!!, table, before, trader.id) }, table, trader)
            }
            agreed.madeHere.formUnion(new)
            gone.append((table, deleted))
        }
        // Strategies go last, after what names them.
        for (table, ids) in gone.reversed() {
            for start in stride(from: 0, to: ids.count, by: 100) {
                let some = ids[start..<min(start + 100, ids.count)].map(\.key).joined(separator: ",")
                _ = try await trader.ask(
                    "rest/v1/\(table.rawValue)?id=in.(\(some))&user_id=eq.\(trader.id.key)",
                    method: "DELETE",
                    prefer: "return=minimal"
                )
            }
            agreed.madeHere.subtract(ids)
        }

        for table in Table.allCases { agreed.rows[table] = (settled[table] ?? [:]).compactMapValues { $0 } }
        keep { book in
            // Something may have been written while the server was answering, so settle once more against what is here
            // now.
            let now = Self.rows(book)
            for table in Table.allCases {
                for (id, result) in settled[table] ?? [:] {
                    let here = now[table]?[id]
                    let end = Self.settle(base: mine[table]?[id], mine: here, theirs: result)
                    if end != here {
                        Self.put(end, id, table, at: theirs[table]?[id]?.at, from: theirs[table]?[id]?.from, in: &book)
                    }
                }
            }
            book.agreed = agreed
        }
        // Not written down yet, so it is not agreed yet either.
        if saveFailed { throw Server.Failure.unreachable }
    }

    private var stamp: Cells {
        ["updated_at": .text(Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))]
    }

    private func row(_ id: UUID, _ cells: Cells, _ table: Table, _ book: Book, _ user: UUID) -> Cells {
        var row = cells
        let at: Date?
        switch table {
        case .strategies:
            let strategy = book.strategies.first { $0.id == id }
            row["source_strategy_id"] = .id(strategy?.copiedFrom)
            at = strategy?.at
        case .entries:
            row["trade_context"] = .text("backtest")
            at = book.tests.first { $0.id == id }?.at
        case .backtest_reflections:
            at = book.writeUps.first { $0.id == id }?.at
        }
        row["id"] = .id(id)
        row["user_id"] = .id(user)
        row["created_at"] = .text((at ?? .now).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        return row
    }

    private func add(_ rows: [Cells], _ table: Table, _ trader: Trader) async throws {
        func send(_ rows: [Cells]) async throws {
            _ = try await trader.ask(
                "rest/v1/\(table.rawValue)",
                method: "POST",
                json: JSONEncoder().encode(rows),
                prefer: "return=minimal"
            )
        }
        do { try await send(rows) } catch Server.Failure.broken(409, _) where table == .strategies {
            // The strategy one was copied from has been deleted since.
            try await send(rows.map { $0.merging(["source_strategy_id": .none]) { $1 } })
        }
    }

    private func write(_ cells: Cells, _ method: String, _ path: String, _ trader: Trader) async throws {
        _ = try await trader.ask(
            "rest/v1/\(path)&user_id=eq.\(trader.id.key)",
            method: method,
            json: JSONEncoder().encode(cells),
            prefer: "return=minimal"
        )
    }

    // MARK: Deleting everything

    /// Takes what this phone wrote out of the account. Shared things stay, the same as shared trades, and so does what
    /// was written on the website.
    @MainActor func erase(_ trader: Trader) async throws {
        let ids = (book.agreed?.madeHere ?? []).map(\.key).sorted()
        for table in [Table.entries, .backtest_reflections, .strategies] {
            for start in stride(from: 0, to: ids.count, by: 100) {
                let some = ids[start..<min(start + 100, ids.count)].joined(separator: ",")
                _ = try await trader.ask(
                    "rest/v1/\(table.rawValue)?id=in.(\(some))&user_id=eq.\(trader.id.key)&is_public=is.false",
                    method: "DELETE",
                    prefer: "return=minimal"
                )
            }
        }
    }

    @MainActor func forget(phoneToo: Bool) {
        asked = nil
        if phoneToo { erase() } else { keep { $0.agreed = nil } }
    }

    // MARK: Other traders

    struct Shared: Identifiable, Equatable {
        var id: UUID { strategy.id }
        var strategy: Strategy
        var trader: String
        var owner: UUID
    }

    /// Strategies other traders chose to share: the newest ones, or one of them.
    static func shared(_ id: UUID?, _ trader: Trader) async throws -> [Shared] {
        let which = id.map { "&id=eq.\($0.key)" } ?? "&user_id=neq.\(trader.id.key)&order=created_at.desc&limit=50"
        return try await readShared(which, trader)
    }

    /// What one trader chose to share, newest first.
    static func shared(by owner: UUID, _ trader: Trader) async throws -> [Shared] {
        try await readShared("&user_id=eq.\(owner.key)&order=created_at.desc&limit=50", trader)
    }

    private static func readShared(_ which: String, _ trader: Trader) async throws -> [Shared] {
        let columns = (["id", "user_id", "created_at"] + Table.strategies.columns).joined(separator: ",")
        let data = try await trader.ask(
            "rest/v1/strategies?select=\(columns),profiles(username)&is_public=is.true\(which)"
        )
        struct Who: Decodable {
            struct Profile: Decodable { var username: String? }
            var user_id: UUID
            var profiles: Profile?
        }
        guard let who = try? JSONDecoder().decode([Who].self, from: data) else { throw Server.Failure.broken(200) }
        return zip(try read(.strategies, data), who).map { row, who in
            var book = Book()
            put(row.cells, row.id, .strategies, at: row.at, from: nil, in: &book)
            return Shared(
                strategy: book.strategies[0],
                trader: who.profiles?.username ?? "a trader",
                owner: who.user_id
            )
        }
    }
}

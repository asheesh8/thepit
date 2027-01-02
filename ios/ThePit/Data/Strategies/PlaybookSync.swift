import Foundation

/// Keeps strategies, tests and write-ups the same on the phone and the website, which also writes them.
extension Playbook: Companion {
    private static let page = 1000

    /// A column list and a date, for reading.
    struct Row {
        var id: UUID, at: Date?, from: UUID?, cells: Cells
    }

    static func read(_ table: Table, _ data: Data) throws -> [Row] {
        guard let rows = try? JSONDecoder().decode([Cells].self, from: data) else { throw Server.Failure.unreadable }
        return rows.compactMap { row in
            guard let id = row[.id].id else { return nil }
            return Row(
                id: id,
                at: date(row[.createdAt].text),
                from: row[.copiedFrom].id,
                cells: Cells(uniqueKeysWithValues: table.columns.map { ($0, row[$0] ?? .none) })
            )
        }
    }

    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }

    private static func text(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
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
            try await exchange(trader)
            asked = .now
        }
    }

    /// What both sides should hold, worked out before anything is sent.
    private struct Differences {
        /// Nil for a row that is deleted.
        var settled: [Table: [UUID: Cells?]] = [:]
        var changed: [Table: [(id: UUID, columns: Cells)]] = [:]
        var new: [Table: [UUID]] = [:]
        var deleted: [Table: [UUID]] = [:]

        func isGone(_ strategy: UUID) -> Bool { (settled[.strategies]?[strategy] ?? nil) == nil }
    }

    @MainActor private func exchange(_ trader: Trader) async throws {
        let before = book
        let mine = Self.rows(before)
        var agreed = before.agreed.flatMap { $0.user == trader.id ? $0 : nil } ?? Agreed(user: trader.id)
        var theirs: [Table: [UUID: Row]] = [:]
        for table in Table.allCases { theirs[table] = try await Self.everything(table, trader) }

        let differences = Self.compare(mine: mine, theirs: theirs, base: agreed.rows)
        try await send(differences, from: before, trader)

        for table in Table.allCases {
            agreed.madeHere.formUnion(differences.new[table] ?? [])
            agreed.madeHere.subtract(differences.deleted[table] ?? [])
            agreed.rows[table] = (differences.settled[table] ?? [:]).compactMapValues { $0 }
        }
        keep { book in
            Self.bring(differences.settled, into: &book, sentFrom: mine, theirs: theirs)
            book.agreed = agreed
        }
        // Not written down yet, so it is not agreed yet either.
        if saveFailed { throw Server.Failure.unreachable }
    }

    private static func compare(
        mine: [Table: [UUID: Cells]],
        theirs: [Table: [UUID: Row]],
        base: [Table: [UUID: Cells]]
    ) -> Differences {
        var found = Differences()
        // Strategies come first in `Table`, so they are settled before what names them.
        for table in Table.allCases {
            let here = mine[table] ?? [:]
            let there = theirs[table] ?? [:]
            let last = base[table] ?? [:]
            for id in Set(here.keys).union(there.keys).union(last.keys) {
                var result = settle(base: last[id], mine: here[id], theirs: there[id]?.cells)
                if table != .strategies, let strategy = result?[.strategy].id, found.isGone(strategy) {
                    // The website drops a strategy's write-ups with it, and unlinks its tests.
                    if table == .entries { result?[.strategy] = Cell.none } else { result = nil }
                }
                found.settled[table, default: [:]][id] = .some(result)
                switch (result, there[id]?.cells) {
                case (nil, nil): break
                case (nil, _?): found.deleted[table, default: []].append(id)
                case (_?, nil): found.new[table, default: []].append(id)
                case (let result?, let old?):
                    let columns = result.filter { $0.value != old[$0.key] }
                    if !columns.isEmpty { found.changed[table, default: []].append((id, columns)) }
                }
            }
        }
        return found
    }

    private func send(_ differences: Differences, from book: Book, _ trader: Trader) async throws {
        for table in Table.allCases {
            for (id, columns) in differences.changed[table] ?? [] {
                try await write(
                    columns.merging(stamp) { $1 },
                    "PATCH",
                    "\(table.rawValue)?id=eq.\(id.key)",
                    trader
                )
            }
            let new = (differences.new[table] ?? []).compactMap { id in
                differences.settled[table]?[id]?.map { cells in row(id, cells, table, book, trader.id) }
            }
            for start in stride(from: 0, to: new.count, by: 500) {
                try await add(Array(new[start..<min(start + 500, new.count)]), table, trader)
            }
        }
        // Strategies go last, after what names them.
        for table in Table.allCases.reversed() {
            try await delete((differences.deleted[table] ?? []).map(\.key), from: table, trader)
        }
    }

    /// Something may have been written while the server was answering, so this settles once more against what is here
    /// now.
    private static func bring(
        _ settled: [Table: [UUID: Cells?]],
        into book: inout Book,
        sentFrom sent: [Table: [UUID: Cells]],
        theirs: [Table: [UUID: Row]]
    ) {
        let now = rows(book)
        for table in Table.allCases {
            for (id, result) in settled[table] ?? [:] {
                let here = now[table]?[id]
                let end = settle(base: sent[table]?[id], mine: here, theirs: result)
                guard end != here else { continue }
                let row = theirs[table]?[id]
                put(end, id, table, at: row?.at, from: row?.from, in: &book)
            }
        }
    }

    /// Only the trader's own rows. A hundred at a time, so the address doesn't get too long.
    private func delete(_ ids: [String], from table: Table, only filter: String = "", _ trader: Trader) async throws {
        for start in stride(from: 0, to: ids.count, by: 100) {
            let some = ids[start..<min(start + 100, ids.count)].joined(separator: ",")
            _ = try await trader.ask(
                "rest/v1/\(table.rawValue)?id=in.(\(some))&user_id=eq.\(trader.id.key)\(filter)",
                method: "DELETE",
                prefer: "return=minimal"
            )
        }
    }

    private var stamp: Cells {
        Cells([.updatedAt: .text(Self.text(.now))])
    }

    private func row(_ id: UUID, _ cells: Cells, _ table: Table, _ book: Book, _ user: UUID) -> Cells {
        var row = cells
        let at: Date?
        switch table {
        case .strategies:
            let strategy = book.strategies.first { $0.id == id }
            row[.copiedFrom] = .id(strategy?.copiedFrom)
            at = strategy?.at
        case .entries:
            row[.kindOfTrade] = .text("backtest")
            at = book.tests.first { $0.id == id }?.at
        case .backtest_reflections:
            at = book.writeUps.first { $0.id == id }?.at
        }
        row[.id] = .id(id)
        row[.owner] = .id(user)
        row[.createdAt] = .text(Self.text(at ?? .now))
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
        do { try await send(rows) } catch Server.Failure.turnedDown(status: 409, _) where table == .strategies {
            // The strategy one was copied from has been deleted since.
            try await send(rows.map { $0.merging(Cells([.copiedFrom: .none])) { $1 } })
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
            try await delete(ids, from: table, only: "&is_public=is.false", trader)
        }
    }

    @MainActor func forget(phoneToo: Bool) {
        asked = nil
        if phoneToo { erase() } else { keep { $0.agreed = nil } }
    }
}

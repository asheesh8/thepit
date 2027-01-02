import Foundation
import Observation

/// What the trader already has on the website, brought down to read: trades and pinned rules. Website trades never
/// count against the day's stop, because most of them are saved there as practice.
@MainActor @Observable
final class Website {
    struct Entry: Codable, Identifiable, Equatable {
        var id: UUID
        var symbol: String
        var direction: String
        var pnl: Double?
        var reflection: String
        var at: Date
        var day: TradingDay { TradingDay(at) }
        /// Nil when the trader didn't write down a result.
        var result: Int? { pnl.map { Int(max(-9_999_999, min(9_999_999, $0)).rounded()) } }
    }

    struct Rule: Codable, Identifiable, Equatable {
        var id: UUID
        var body: String
    }

    private struct Kept: Codable, Equatable {
        var trades: [Entry] = []
        var rules: [Rule] = []
        /// Vault accounts that were already offered to the phone, so one removed here doesn't come back.
        var seen: Set<UUID> = []
    }

    private var kept: Kept
    @ObservationIgnored private let file: SavedFile
    @ObservationIgnored private var fetched: Date?

    init(file: URL) {
        self.file = SavedFile(file)
        // Only a copy of what the website has. If it can't be read, the next fetch brings it again.
        kept = self.file.read().flatMap { try? JSONDecoder().decode(Kept.self, from: $0) } ?? Kept()
    }

    var rules: [Rule] { kept.rules }

    /// Trades written on the website. The ones sent from a phone are in the log already.
    func trades(besides log: [Trade]) -> [Entry] {
        let here = Set(log.map(\.id))
        return kept.trades.filter { !here.contains($0.id) }
    }

    func forget() {
        kept = Kept()
        fetched = nil
        file.erase()
    }

    // MARK: Fetching

    private struct TradeRow: Decodable {
        var id: UUID
        var symbol: String
        var direction: String
        var pnl: Double?
        var reflection: String
        var created_at: String
    }
    private struct VaultRow: Decodable {
        var id: UUID
        var firm_name: String
        var account_type: String
        var account_size: Double
        var profit_target: Double
        var max_drawdown: Double
        var daily_drawdown: Double
        var current_balance: Double
    }

    /// Brings everything down again, at most once every five minutes unless `now`.
    /// `known` are accounts the journal has heard of, including ones that were removed.
    func fetch(_ trader: Trader, into ledger: Ledger, known: Set<String>, now: Bool) async throws {
        if !now, let fetched, Date.now.timeIntervalSince(fetched) < 300 { return }
        let mine = "user_id=eq.\(trader.id.uuidString.lowercased())"
        let trades: [TradeRow] = try await all(
            "entries?select=id,symbol,direction,pnl,reflection,created_at&\(mine)&trade_context=neq.backtest&order=created_at.desc,id",
            trader
        )
        let rules: [Rule] = try await all(
            "pinned_rules?select=id,body&\(mine)&is_pinned=is.true&order=context,sort_order,created_at,id",
            trader
        )
        let vault: [VaultRow] = try await all(
            "prop_accounts?select=id,firm_name,account_type,account_size,profit_target,max_drawdown,daily_drawdown,current_balance&\(mine)&status=in.(active,payout_pending)&order=created_at,id",
            trader
        )

        var next = kept
        next.trades = trades.compactMap { row in
            Self.date(row.created_at).map {
                Entry(
                    id: row.id,
                    symbol: row.symbol,
                    direction: row.direction,
                    pnl: row.pnl,
                    reflection: row.reflection,
                    at: $0
                )
            }
        }
        next.rules = rules
        for row in vault
        where next.seen.insert(row.id).inserted && !known.contains(row.id.key) && ledger.account(row.id) == nil {
            let account = Self.account(row)
            // The same name is almost surely the same account, set up on the phone already.
            guard !account.name.isEmpty,
                !ledger.book.accounts.contains(where: { $0.name.lowercased() == account.name.lowercased() })
            else { continue }
            ledger.add(account)
        }
        if ledger.saveFailed { throw Server.Failure.broken(0) }
        fetched = .now
        guard next != kept else { return }
        kept = next
        try? file.write(JSONEncoder().encode(next))
    }

    /// The Vault doesn't know how a limit moves, so the phone asks before it says how much room is left.
    /// It fills in 10%, 10% and 5% by itself, so those numbers say nothing about the firm.
    private static func account(_ row: VaultRow) -> PropAccount {
        let size = row.account_size
        func chosen(_ value: Double, unless share: Double) -> Int? {
            value <= 0 || abs(value - size * share) < 1 || value > 9_999_999 ? nil : Int(value.rounded())
        }
        func whole(_ value: Double) -> Int { Int(max(-9_999_999, min(9_999_999, value)).rounded()) }
        let name = [row.firm_name, row.account_type].map { $0.trimmingCharacters(in: .whitespaces) }.filter {
            !$0.isEmpty
        }.joined(separator: " ")
        var account = PropAccount(
            name: String(name.prefix(30)),
            start: whole(size),
            maxLoss: chosen(row.max_drawdown, unless: 0.1) ?? 0,
            rule: .unknown,
            target: chosen(row.profit_target, unless: 0.1),
            dailyLoss: chosen(row.daily_drawdown, unless: 0.05),
            balance: whole(row.current_balance)
        )
        account.id = row.id
        return account
    }

    /// Supabase gives at most 1,000 rows at a time.
    private func all<T: Decodable>(_ query: String, _ trader: Trader) async throws -> [T] {
        var rows: [T] = []
        while true {
            let data = try await trader.ask("rest/v1/\(query)&limit=1000&offset=\(rows.count)")
            guard let page = try? JSONDecoder().decode([T].self, from: data) else { throw Server.Failure.broken(200) }
            rows += page
            if page.count < 1000 { return rows }
        }
    }

    /// "2027-01-01T15:07:00.123456+00:00", with or without the fraction.
    static func date(_ text: String) -> Date? {
        let plain = text.replacing(#/\.\d+/#, with: "")
        return ISO8601DateFormatter().date(from: plain)
    }
}

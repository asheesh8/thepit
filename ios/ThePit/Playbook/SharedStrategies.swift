import Foundation

/// Strategies other traders chose to share.
extension Playbook {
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

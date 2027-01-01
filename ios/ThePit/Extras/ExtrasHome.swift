import Foundation

/// Where Community Needs, whys and lists of links come from: ThePit's server, or made-up ones.
@MainActor protocol ExtrasHome: AnyObject {
    func needs() async throws -> NeedsList
    func ask(_ title: String, because details: String) async throws -> UUID
    func want(_ need: UUID, on: Bool) async throws
    /// Only for whoever runs the app. The database checks.
    func set(_ need: UUID, _ status: Need.Status) async throws
    func remove(need: UUID) async throws

    /// Nil when there is nobody there, or when one of the two blocked the other.
    func extras(of person: UUID) async throws -> ProfileExtras?
    /// Puts the why on the trader's own page. Empty takes it off.
    func show(why: String) async throws
    func add(link title: String, _ address: URL, _ category: ShelfLink.Category, place: Int) async throws
    func remove(link: UUID) async throws
}

extension LiveFloor: ExtrasHome {
    func needs() async throws -> NeedsList { try await call("needs_list") ?? NeedsList() }
    func ask(_ title: String, because details: String) async throws -> UUID {
        guard let id: UUID = try await call("ask_need", ["title": title, "details": details]) else { throw Server.Failure.broken(200) }
        return id
    }
    func want(_ need: UUID, on: Bool) async throws {
        let me = try mine()
        if on {
            try await write("feature_request_votes?on_conflict=request_id,user_id", ["request_id": need.key, "user_id": me], prefer: "resolution=ignore-duplicates")
        } else {
            try await write("feature_request_votes?request_id=eq.\(need.key)&user_id=eq.\(me)", method: "DELETE")
        }
    }
    func set(_ need: UUID, _ status: Need.Status) async throws { try await write("feature_requests?id=eq.\(need.key)", ["status": status.rawValue], method: "PATCH") }
    func remove(need: UUID) async throws { try await write("feature_requests?id=eq.\(need.key)", method: "DELETE") }

    func extras(of person: UUID) async throws -> ProfileExtras? { try await call("floor_extras", ["who": person.key]) }
    func show(why: String) async throws { try await write("profiles?id=eq.\(mine())", ["goal_text": why], method: "PATCH") }
    func add(link title: String, _ address: URL, _ category: ShelfLink.Category, place: Int) async throws {
        try await write("resources", ["user_id": mine(), "title": title, "url": address.absoluteString, "category": category.rawValue, "sort_order": place])
    }
    func remove(link: UUID) async throws { try await write("resources?id=eq.\(link.key)", method: "DELETE") }
}

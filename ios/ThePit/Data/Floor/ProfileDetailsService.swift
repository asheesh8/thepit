import Foundation

/// Where whys and links come from: ThePit's server, or made-up ones for trying the app out.
@MainActor protocol ProfileDetailsService: AnyObject {
    /// Nil when there is nobody there, or when one of the two blocked the other.
    func loadDetails(of person: UUID) async throws -> ProfileDetails?
    /// Puts the why on the trader's own page. An empty one takes it off.
    func showWhy(_ why: String) async throws
    /// `position` is its place in the list, from 0.
    func addLink(_ title: String, to address: URL, as category: ResourceLink.Category, position: Int) async throws
    func removeLink(_ id: UUID) async throws
}

extension LiveFloorService: ProfileDetailsService {
    var profileDetails: ProfileDetailsService { self }

    func loadDetails(of person: UUID) async throws -> ProfileDetails? {
        try await call("floor_extras", ["who": person.key])
    }

    func showWhy(_ why: String) async throws {
        try await write("profiles?id=eq.\(mine())", ["goal_text": why], method: "PATCH")
    }

    func addLink(_ title: String, to address: URL, as category: ResourceLink.Category, position: Int) async throws {
        try await write(
            "resources",
            [
                "user_id": mine(),
                "title": title,
                "url": address.absoluteString,
                "category": category.rawValue,
                "sort_order": position,
            ]
        )
    }

    func removeLink(_ id: UUID) async throws {
        try await write("resources?id=eq.\(id.key)", method: "DELETE")
    }
}

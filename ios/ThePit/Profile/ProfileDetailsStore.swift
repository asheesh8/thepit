import Foundation
import Observation

/// The whys and links of everyone whose page was opened, and the trader's own.
@MainActor @Observable
final class ProfileDetailsStore {
    private var detailsByPerson: [UUID: ProfileDetails] = [:]
    /// Nil when the app has no server.
    @ObservationIgnored private let service: ProfileDetailsService?

    init(service: ProfileDetailsService?) {
        self.service = service
    }

    /// Nil until they arrive.
    func details(of person: UUID) -> ProfileDetails? {
        detailsByPerson[person]
    }

    func load(_ person: UUID) async throws {
        guard let service else { return }
        detailsByPerson[person] = try await service.loadDetails(of: person) ?? ProfileDetails()
    }

    /// Puts the why on my page, where others can read it. An empty one takes it off.
    func showWhy(_ why: String, onPageOf me: UUID) async throws {
        try await service?.showWhy(why)
        detailsByPerson[me, default: ProfileDetails()].why = why
    }

    /// A new link goes last.
    func addLink(
        _ title: String,
        to address: URL,
        as category: ResourceLink.Category,
        onPageOf me: UUID
    ) async throws {
        let position = detailsByPerson[me]?.links.count ?? 0
        try await service?.addLink(title, to: address, as: category, position: position)
        try await load(me)
    }

    func removeLink(_ id: UUID, fromPageOf me: UUID) async throws {
        try await service?.removeLink(id)
        detailsByPerson[me]?.links.removeAll { $0.id == id }
    }

    /// For when somebody else signs in.
    func forget() {
        detailsByPerson = [:]
    }
}

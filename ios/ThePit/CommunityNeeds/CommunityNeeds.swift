import Foundation
import Observation

/// What traders asked the app to do, as far as this phone knows. Its pages read from here and change it from here.
@MainActor @Observable
final class CommunityNeeds {
    /// The three lists on the page.
    enum Section: String, CaseIterable {
        case wanted = "Wanted"
        case built = "Built"
        case notNow = "Not now"

        init(_ status: FeatureRequest.Status) {
            switch status {
            case .open, .planned, .building: self = .wanted
            case .shipped: self = .built
            case .declined: self = .notNow
            }
        }
    }

    var section = Section.wanted
    /// Nil until the first time they arrive.
    private(set) var requests: [FeatureRequest]?
    /// This trader runs the app, so they can change where a request stands.
    private(set) var isOwner = false
    /// The tab the trader was on before they came here, so they can go back to it.
    var openedFromTab = Tab.today
    /// The pages that were open on the Floor then.
    var openedFromPath: [Floor.Stop] = []

    /// Nil when the app has no server.
    @ObservationIgnored private let service: CommunityNeedsService?

    init(service: CommunityNeedsService?) {
        self.service = service
    }

    // MARK: Reading

    /// The requests in the section that is open. Nil until they arrive.
    var requestsInSection: [FeatureRequest]? {
        requests?.filter { Section($0.status) == section }
    }

    func request(_ id: UUID) -> FeatureRequest? {
        requests?.first { $0.id == id }
    }

    /// Something like this that was asked for before.
    func requestLike(_ typed: String) -> FeatureRequest? {
        requests?.mostLike(typed)
    }

    // MARK: Doing

    func load() async throws {
        guard let list = try await service?.loadRequests() else { return }
        isOwner = list.isOwner
        requests = keepingPlaces(list.requests)
    }

    func ask(for title: String, because reason: String) async throws {
        let sentence = title.prefix(1).uppercased() + title.dropFirst()
        try await service?.ask(for: sentence, because: reason)
        try await load()
        section = .wanted
    }

    /// Shows at once, and goes back if the server says no.
    func toggleVote(for request: FeatureRequest) async throws {
        let wantsIt = !request.hasMyVote
        showVote(wantsIt, for: request.id)
        do {
            try await service?.setVote(wantsIt, for: request.id)
        } catch {
            showVote(!wantsIt, for: request.id)
            throw error
        }
    }

    func setStatus(_ status: FeatureRequest.Status, of id: UUID) async throws {
        try await service?.setStatus(status, of: id)
        change(id) { $0.status = status }
    }

    func takeDown(_ id: UUID) async throws {
        try await service?.takeDown(request: id)
        requests?.removeAll { $0.id == id }
    }

    /// For when somebody else signs in.
    func forget() {
        requests = nil
        isOwner = false
        section = .wanted
    }

    // MARK: Helpers

    /// A vote can change the server's order. Requests already on the screen keep their places, so that nothing moves
    /// under a finger, and new ones go on top.
    private func keepingPlaces(_ newRequests: [FeatureRequest]) -> [FeatureRequest] {
        guard let shown = requests else { return newRequests }
        let shownIDs = shown.map(\.id)
        let arrived = newRequests.filter { !shownIDs.contains($0.id) }
        let stayed = shownIDs.compactMap { id in newRequests.first { $0.id == id } }
        return arrived + stayed
    }

    private func showVote(_ wantsIt: Bool, for id: UUID) {
        change(id) { request in
            // The list may have been loaded again since the tap, with the vote already in it.
            guard request.hasMyVote != wantsIt else { return }
            request.hasMyVote = wantsIt
            request.voteCount += wantsIt ? 1 : -1
        }
    }

    private func change(_ id: UUID, _ edit: (inout FeatureRequest) -> Void) {
        guard var edited = requests, let index = edited.firstIndex(where: { $0.id == id }) else { return }
        edit(&edited[index])
        requests = edited
    }
}

extension Pit {
    /// Community Needs opens from Settings and stays on the tab the trader was on. Its pages are the Floor's, because
    /// they need the same account and the same signed rules.
    @MainActor func openCommunityNeeds() {
        floor.communityNeeds.openedFromTab = tab
        floor.communityNeeds.openedFromPath = floor.path
        if floor.service?.isOpen == true {
            floor.path = []
            page = .communityNeeds
        } else {
            // Signing in happens on the Floor's own tab. Community Needs is there right after it.
            show(.floor)
        }
        floor.open(.communityNeeds)
    }

    @MainActor func closeCommunityNeeds() {
        show(floor.communityNeeds.openedFromTab)
        page = .settings
        floor.path = floor.communityNeeds.openedFromPath
    }

    /// From the list or from a request's own page. Says what went wrong if it doesn't work.
    @MainActor func toggleVote(for request: FeatureRequest) {
        Task {
            await floor.attempt { try await floor.communityNeeds.toggleVote(for: request) }
        }
    }
}

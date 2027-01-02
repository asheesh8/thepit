#if DEBUG
import Foundation

/// Made-up requests, for trying the app out and for tests. Nothing leaves the phone.
@MainActor final class MadeUpCommunityNeeds: CommunityNeedsService {
    private let me: UUID
    private var list: FeatureRequestList

    /// `-owner` in the launch arguments makes the trader the one who runs the app.
    init(me: UUID) {
        self.me = me
        list = FeatureRequestList(
            isOwner: ProcessInfo.processInfo.arguments.contains("-owner"),
            requests: Self.examples
        )
    }

    func loadRequests() async throws -> FeatureRequestList { list }

    func ask(for title: String, because reason: String) async throws {
        try MadeUpWordFilter.check(title, reason)
        list.requests.append(
            FeatureRequest(
                id: UUID(),
                authorID: me,
                authorName: "me_trading",
                title: title,
                reason: reason,
                askedAt: Clock.now,
                voteCount: 1,
                hasMyVote: true
            )
        )
    }

    func setVote(_ wantsIt: Bool, for request: UUID) async throws {
        guard let index = index(of: request), list.requests[index].hasMyVote != wantsIt else { return }
        list.requests[index].hasMyVote = wantsIt
        list.requests[index].voteCount += wantsIt ? 1 : -1
    }

    func setStatus(_ status: FeatureRequest.Status, of request: UUID) async throws {
        guard let index = index(of: request) else { return }
        list.requests[index].status = status
    }

    func takeDown(request: UUID) async throws {
        list.requests.removeAll { $0.id == request }
    }

    private func index(of request: UUID) -> Int? {
        list.requests.firstIndex { $0.id == request }
    }

    private static var examples: [FeatureRequest] {
        [
            example(
                "dee_trades",
                "See my trades by session",
                .building,
                votes: 14,
                daysAgo: 9,
                hasMyVote: true,
                because: "I think my New York trades are worse than London, but I can’t check it."
            ),
            example(
                "marcus",
                "Bring trades in from Topstep",
                .planned,
                votes: 11,
                daysAgo: 6,
                because: "Typing twelve trades after a red day is the last thing I want to do."
            ),
            example("lena_es", "A widget with what’s left today", .open, votes: 6, daysAgo: 3),
            example(
                "kofi",
                "Remind me to close the day",
                .open,
                votes: 4,
                daysAgo: 1,
                because: "I forget on the green days."
            ),
            example("marcus", "Chart pictures on a trade", .shipped, votes: 9, daysAgo: 30),
            example("tobias", "Copy trades from someone else", .declined, votes: 2, daysAgo: 20),
        ]
    }

    private static func example(
        _ author: String,
        _ title: String,
        _ status: FeatureRequest.Status,
        votes: Int,
        daysAgo: Double,
        hasMyVote: Bool = false,
        because reason: String = ""
    ) -> FeatureRequest {
        FeatureRequest(
            id: UUID(),
            authorID: UUID(),
            authorName: author,
            title: title,
            reason: reason,
            status: status,
            askedAt: Clock.now.addingTimeInterval(-daysAgo * 86_400),
            voteCount: votes,
            hasMyVote: hasMyVote
        )
    }
}

/// Stands in for the server's word filter, with one word that is on its list.
enum MadeUpWordFilter {
    static func check(_ texts: String...) throws {
        let isRude = texts.contains { $0.lowercased().contains("kys") }
        if isRude { throw FloorProblem.wordNotAllowed }
    }
}
#endif

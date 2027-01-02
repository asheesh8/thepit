import Foundation
import Testing

@testable import ThePit

/// Community Needs against a real database, including the ways people might try to get around its rules.
@MainActor @Suite(.serialized) struct CommunityNeedsTests {
    private typealias Member = FloorTests.Member

    /// Asks as somebody, and finds the request again the way the app does.
    private func ask(_ title: String, because reason: String = "", as person: Member) async throws -> UUID {
        try await person.floor.ask(for: title, because: reason)
        let requests = try await person.floor.loadRequests().requests
        let mine = requests.first { $0.authorID == person.id && $0.title == title.trimmingCharacters(in: .whitespaces) }
        return try #require(mine).id
    }

    private func request(_ id: UUID, seenBy person: Member) async throws -> FeatureRequest? {
        try await person.floor.loadRequests().requests.first { $0.id == id }
    }

    @Test func everyoneHasOneVote() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let id = try await ask("  Filter my log by session ", because: "My New York trades look worse.", as: ann)

        let asked = try #require(try await request(id, seenBy: bo))
        #expect(asked.title == "Filter my log by session")
        #expect(asked.reason == "My New York trades look worse.")
        #expect(asked.status == .open)
        #expect(asked.voteCount == 1, "Whoever asks wants it")
        #expect(!asked.hasMyVote)
        #expect(asked.authorName.hasPrefix("ann"))
        #expect(abs(asked.askedAt.timeIntervalSinceNow) < 60)

        for _ in 1...3 { try await bo.floor.setVote(true, for: id) }
        let wanted = try #require(try await request(id, seenBy: bo))
        #expect(wanted.voteCount == 2, "However often it is sent")
        #expect(wanted.hasMyVote)

        try await bo.floor.setVote(false, for: id)
        #expect(try await request(id, seenBy: bo)?.voteCount == 1)

        try await ann.floor.takeDown(request: id)
        #expect(try await request(id, seenBy: bo) == nil)
    }

    @Test func onlyTheOwnerDecides() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let id = try await ask("A darker version", as: ann)
        #expect(try await !ann.floor.loadRequests().isOwner)
        for person in [ann, bo] {
            // It may refuse or quietly do nothing. Only the status afterwards matters.
            try? await person.floor.setStatus(.shipped, of: id)
            #expect(try await request(id, seenBy: ann)?.status == .open)
        }
        try await bo.floor.takeDown(request: id)
        #expect(try await request(id, seenBy: ann) != nil, "Nobody takes down what someone else asked for")

        // Nobody can make themselves the owner, or see who is.
        #expect(try await rawAnswer("app_admins", ["user_id": bo.id.key], as: bo).contains(notAllowed))
        #expect(try await bo.trader.rows("app_admins").isEmpty)
    }

    @Test func aRequestCannotBeForged() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        let id = try await ask("A darker version", as: ann)

        // Not already built, not backdated, and not in somebody else's name.
        let forged: [[String: String]] = [
            ["user_id": bo.id.key, "title": "x", "status": "shipped"],
            ["user_id": bo.id.key, "title": "x", "created_at": "2000-01-01"],
            ["user_id": ann.id.key, "title": "x"],
        ]
        for row in forged {
            #expect(try await rawAnswer("feature_requests", row, as: bo).contains(notAllowed), "\(row)")
        }
        // Not reworded after people voted for it.
        let reworded = try await rawAnswer("feature_requests?id=eq.\(id.key)", ["title": "y"], as: ann, method: "PATCH")
        #expect(reworded.contains(notAllowed))

        // Nor a vote for somebody else, or theirs taken away.
        let voteForCy = ["request_id": id.key, "user_id": cy.id.key]
        #expect(try await rawAnswer("feature_request_votes", voteForCy, as: bo).contains(notAllowed))
        let annsVote = "feature_request_votes?request_id=eq.\(id.key)&user_id=eq.\(ann.id.key)"
        _ = try await rawAnswer(annsVote, nil, as: bo, method: "DELETE")
        #expect(try await request(id, seenBy: ann)?.voteCount == 1)
    }

    @Test func aVisitorSeesNothing() async throws {
        let ann = try await Member("ann")
        _ = try await ask("Something", as: ann)
        let calls: [(name: String, body: [String: String])] = [
            ("needs_list", [:]), ("ask_need", ["title": "x"]), ("floor_extras", ["who": ann.id.key]),
        ]
        for call in calls {
            #expect(try await rawAnswer("rpc/\(call.name)", call.body, as: nil).contains(notAllowed), "\(call.name)")
        }
        #expect(try await ann.trader.rows("feature_requests", visitor: true).isEmpty)
        #expect(try await ann.trader.rows("feature_request_votes", visitor: true).isEmpty)
    }

    @Test func rudeEmptyAndLongRequestsAreRefused() async throws {
        let ann = try await Member("ann")
        await expect(.wordNotAllowed) { try await ann.floor.ask(for: "kys", because: "") }
        await expect(.wordNotAllowed) { try await ann.floor.ask(for: "Fine", because: "k.y.s? no: KYS") }
        await expect(.unexpected) { try await ann.floor.ask(for: "   ", because: "") }
        let tooLong = String(repeating: "a", count: FeatureRequest.longestTitle + 1)
        await expect(.unexpected) { try await ann.floor.ask(for: tooLong, because: "") }
    }

    /// Sent at the same moment, because that is how people get past a limit that only counts.
    @Test(.disabled(if: hasNewerSchema, "It stops at five a minute first"))
    func tenWaitingRequestsIsTheMost() async throws {
        let ann = try await Member("ann")
        let token = ann.trader.access
        let id = ann.id.key
        await withTaskGroup(of: Void.self) { group in
            for number in 1...16 {
                group.addTask {
                    // Six of these are refused, and that is the point.
                    let row = ["user_id": id, "title": "Ask \(number)"]
                    _ = try? await Person.call("rest/v1/feature_requests", row, token)
                }
            }
        }
        #expect(try await ann.trader.rows("feature_requests?user_id=eq.\(id)").count == 10)
        await expect(.tooMany) { try await ann.floor.ask(for: "One more", because: "") }
    }

    @Test(.enabled(if: hasNewerSchema)) func askingTooFastIsRefused() async throws {
        let ann = try await Member("ann")
        for number in 1...5 { try await ann.floor.ask(for: "Ask \(number)", because: "") }
        await expect(.tooFast) { try await ann.floor.ask(for: "One more", because: "") }
    }

    @Test func aBlockHidesRequests() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let id = try await ask("Blocked from this", as: ann)
        try await ann.floor.block(bo.id, on: true)
        #expect(try await request(id, seenBy: bo) == nil)
        let vote = ["request_id": id.key, "user_id": bo.id.key]
        #expect(try await rawAnswer("feature_request_votes", vote, as: bo).contains(notAllowed))
    }

    @Test func aReportHidesItFromWhoeverReportedIt() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        let id = try await ask("Buy my signals", as: ann)
        try await bo.floor.report(Reported(.need, id, by: ann.id, name: ""), .selling)
        #expect(try await request(id, seenBy: bo) == nil)
        #expect(try await request(id, seenBy: cy) != nil)
        await expect(.notThere) {
            try await bo.floor.report(Reported(.need, UUID(), by: ann.id, name: ""), .other)
        }
    }
}

/// Noticing that something was asked for before. No server needed.
struct AlreadyAskedTests {
    private let requests = ["Filter my log by session", "Dark mode", "A widget for my stop"].map {
        FeatureRequest(id: UUID(), authorID: UUID(), authorName: "", title: $0, askedAt: .now)
    }

    @Test func findsTheOneWithTheSameWords() {
        #expect(requests.mostLike("to see my trades by session")?.title == "Filter my log by session")
    }

    @Test func wordsThatEveryoneUsesDoNotCount() {
        #expect(requests.mostLike("I want trading") == nil)
    }
}

import Foundation
import Testing

@testable import ThePit

/// Whys and links on people's pages against a real database, including the ways people might try to get around its
/// rules.
@MainActor @Suite(.serialized) struct ProfileDetailsTests {
    private typealias Member = FloorTests.Member

    private func addLink(
        _ title: String,
        to address: String = "example.com",
        as category: ResourceLink.Category = .other,
        position: Int = 0,
        by person: Member
    ) async throws {
        let url = try #require(ResourceLink.webAddress(from: address))
        try await person.floor.addLink(title, to: url, as: category, position: position)
    }

    private func links(of person: Member, seenBy reader: Member) async throws -> [ResourceLink] {
        try #require(try await reader.floor.loadDetails(of: person.id)).links
    }

    // MARK: Whys

    @Test func aWhyIsOnlyOnThePageOnceItIsPutThere() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let why = "to pay off the house"
        ann.phone.store.why = why
        await ann.phone.settle()
        #expect(try await bo.floor.loadDetails(of: ann.id)?.why == "")
        let journal = try await ann.trader.rows("journal_items")
        #expect(journal.allSatisfy { !"\($0)".contains("the house") }, "It isn’t in the journal’s copy either")

        try await ann.floor.showWhy(why)
        #expect(try await bo.floor.loadDetails(of: ann.id)?.why == why)
        let profile = try await ann.trader.rows("profiles?id=eq.\(ann.id.key)&select=goal_text").first
        #expect(profile?["goal_text"] as? String == why, "The website shows the same one")

        try await ann.floor.showWhy("")
        #expect(try await bo.floor.loadDetails(of: ann.id)?.why == "")
    }

    @Test func nobodyChangesSomebodyElsesWhy() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await ann.floor.showWhy("to pay off the house")
        _ = try await rawAnswer("profiles?id=eq.\(ann.id.key)", ["goal_text": "mine now"], as: bo, method: "PATCH")
        #expect(try await ann.floor.loadDetails(of: ann.id)?.why == "to pay off the house")
    }

    @Test func aRudeWhyIsRefused() async throws {
        let ann = try await Member("ann")
        await expect(.wordNotAllowed) { try await ann.floor.showWhy("to kys") }
    }

    // MARK: Links

    @Test func linksKeepTheirOrder() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await addLink(
            "Second",
            to: "https://www.youtube.com/watch?v=abc&t=1",
            as: .mentorship,
            position: 1,
            by: ann
        )
        try await addLink("First", position: 0, by: ann)
        let found = try await links(of: ann, seenBy: bo)
        #expect(found.map(\.title) == ["First", "Second"])
        #expect(found.map(\.siteName) == ["example.com", "youtube.com"])
        #expect(found.last?.category == .mentorship)
        // The website reads them like this.
        #expect(try await ann.trader.rows("resources?user_id=eq.\(ann.id.key)&select=*").count == 2)
    }

    @Test func onlyTheirOwnerAddsOrRemovesLinks() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await addLink("A book", by: ann)
        let link = try #require(try await links(of: ann, seenBy: bo).first)
        try await bo.floor.removeLink(link.id)
        #expect(try await links(of: ann, seenBy: bo).count == 1)
        let forged = ["user_id": ann.id.key, "title": "x", "url": "https://example.com"]
        #expect(try await rawAnswer("resources", forged, as: bo).contains(notAllowed))
        try await ann.floor.removeLink(link.id)
        #expect(try await links(of: ann, seenBy: bo).isEmpty)
    }

    /// The website would have taken these.
    @Test func onlyWebAddressesAreTaken() async throws {
        let ann = try await Member("ann")
        let badAddresses = [
            "javascript:alert(1)", "JavaScript://example.com/%0aalert(1)", "data:text/html,x", "file:///etc/passwd",
            "https://bank.example@evil.example/", "https://example.com/\"onclick=", "https://example.com/a b",
            "http://",
            "https://example.com/" + String(repeating: "a", count: ResourceLink.longestAddress),
        ]
        for address in badAddresses {
            let row = ["user_id": ann.id.key, "title": "x", "url": address]
            #expect(try await rawAnswer("resources", row, as: ann).contains(breaksACheck), "\(address)")
            #expect(ResourceLink.webAddress(from: address) == nil, "\(address)")
        }
        let untitled = ["user_id": ann.id.key, "title": "  ", "url": "https://example.com"]
        #expect(try await rawAnswer("resources", untitled, as: ann).contains(breaksACheck))
    }

    @Test(.disabled(if: hasNewerSchema, "It limits how fast they are added first"))
    func fiftyLinksIsTheMost() async throws {
        let ann = try await Member("ann")
        let fifty = (1...50).map { ["user_id": ann.id.key, "title": "\($0)", "url": "https://example.com"] }
        _ = try await rawAnswer("resources", fifty, as: ann)
        #expect(try await links(of: ann, seenBy: ann).count == 50)
        await expect(.tooMany) { try await addLink("One more", by: ann) }
    }

    // MARK: Blocks and reports

    @Test func aBlockHidesThePage() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await ann.floor.showWhy("to get my time back")
        try await addLink("A book", as: .psychology, by: ann)
        #expect(try await links(of: ann, seenBy: bo).count == 1)
        try await ann.floor.block(bo.id, on: true)
        #expect(try await bo.floor.loadDetails(of: ann.id) == nil)
        #expect(try await ann.floor.loadDetails(of: bo.id) == nil)
        #expect(try await bo.trader.rows("resources?user_id=eq.\(ann.id.key)").isEmpty)
    }

    @Test func aReportedLinkIsHiddenFromWhoeverReportedIt() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        try await addLink("Signals", by: ann)
        let link = try #require(try await links(of: ann, seenBy: bo).first)
        try await bo.floor.report(Reported(.resource, link.id, by: ann.id, name: ""), .selling)
        #expect(try await links(of: ann, seenBy: bo).isEmpty)
        #expect(try await links(of: ann, seenBy: cy).count == 1)
    }
}

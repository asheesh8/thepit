import Foundation
import Testing
@testable import ThePit

/// Community Needs, whys and lists of links against a real database, including the ways people might try to get around the rules.
@MainActor @Suite(.serialized) struct ExtrasTests {
    private typealias Person = FloorTests.Person
    private nonisolated static let newer = ProcessInfo.processInfo.environment["NEWER"] == "yes"

    private func says(_ status: Int, _ work: () async throws -> Void) async {
        do { try await work(); Issue.record("It was allowed") } catch {
            guard case .broken(status, _)? = error as? Server.Failure else { Issue.record("\(error), not \(status)"); return }
        }
    }
    private func refused(_ work: () async throws -> Void) async {
        do { try await work(); Issue.record("It was allowed") } catch { #expect(error as? Server.Failure == .refused) }
    }
    /// What the database answered to a request the app would never make.
    private func raw(_ path: String, _ body: Any?, _ person: Person?, method: String = "POST") async throws -> String {
        String(decoding: try await Trader.call("rest/v1/\(path)", body, person?.trader.access, method: method), as: UTF8.self)
    }
    private func need(_ id: UUID, _ person: Person) async throws -> Need? { try await person.floor.needs().needs.first { $0.id == id } }

    @Test func askingAndWanting() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo")
        let id = try await ann.floor.ask("  Filter my log by session ", because: "My New York trades look worse.")
        let asked = try #require(try await need(id, bo))
        #expect(asked.title == "Filter my log by session" && asked.details == "My New York trades look worse." && asked.status == .open)
        #expect(asked.votes == 1 && !asked.mine && asked.name.hasPrefix("ann") && abs(asked.at.timeIntervalSinceNow) < 60)
        for _ in 1...3 { try await bo.floor.want(id, on: true) }
        let wanted = try #require(try await need(id, bo))
        #expect(wanted.votes == 2 && wanted.mine, "One vote each, however often it is sent")
        try await bo.floor.want(id, on: false)
        #expect(try await need(id, bo)?.votes == 1)
        try await ann.floor.remove(need: id)
        #expect(try await need(id, bo) == nil)
    }

    @Test func onlyTheOwnerDecides() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo")
        let id = try await ann.floor.ask("A darker version", because: "")
        #expect(try await !ann.floor.needs().owner)
        for person in [ann, bo] {
            _ = try? await person.floor.set(id, .shipped)
            #expect(try await need(id, ann)?.status == .open)
        }
        try await bo.floor.remove(need: id)
        #expect(try await need(id, ann) != nil, "Nobody takes down what someone else asked for")
        // Nobody can make themselves the owner, or see who is.
        #expect(try await raw("app_admins", ["user_id": bo.id.key], bo).contains("42501"))
        #expect(try await bo.trader.rows("app_admins").isEmpty)
        // Nor start a request as planned, backdate it, reword it or ask as somebody else.
        #expect(try await raw("feature_requests", ["user_id": bo.id.key, "title": "x", "status": "shipped"], bo).contains("42501"))
        #expect(try await raw("feature_requests", ["user_id": bo.id.key, "title": "x", "created_at": "2000-01-01"], bo).contains("42501"))
        #expect(try await raw("feature_requests?id=eq.\(id.key)", ["title": "y"], ann, method: "PATCH").contains("42501"))
        #expect(try await raw("feature_requests", ["user_id": ann.id.key, "title": "x"], bo).contains("42501"))
        // Nor vote for somebody else, or take their vote away.
        let cy = try await Person("cy")
        #expect(try await raw("feature_request_votes", ["request_id": id.key, "user_id": cy.id.key], bo).contains("42501"))
        _ = try await raw("feature_request_votes?request_id=eq.\(id.key)&user_id=eq.\(ann.id.key)", nil, bo, method: "DELETE")
        #expect(try await need(id, ann)?.votes == 1)
    }

    @Test func aVisitorSeesNothing() async throws {
        let ann = try await Person("ann")
        _ = try await ann.floor.ask("Something", because: "")
        for path in ["needs_list", "ask_need", "floor_extras"] {
            let body: [String: String] = path == "ask_need" ? ["title": "x"] : path == "floor_extras" ? ["who": ann.id.key] : [:]
            #expect(try await raw("rpc/\(path)", body, nil).contains("42501"))
        }
        #expect(try await ann.trader.rows("feature_requests", visitor: true).isEmpty)
        #expect(try await ann.trader.rows("feature_request_votes", visitor: true).isEmpty)
    }

    @Test func wordsLengthsAndHowMany() async throws {
        let ann = try await Person("ann")
        await says(422) { _ = try await ann.floor.ask("kys", because: "") }
        await says(422) { _ = try await ann.floor.ask("Fine", because: "k.y.s? no: KYS") }
        await says(422) { try await ann.floor.show(why: "to kys") }
        await says(400) { _ = try await ann.floor.ask("   ", because: "") }
        await says(400) { _ = try await ann.floor.ask(String(repeating: "a", count: 101), because: "") }
        if Self.newer { return }
        // Ten at once, all at the same moment, and then no more.
        let token = ann.trader.access, id = ann.id.key
        await withTaskGroup(of: Void.self) { group in
            for i in 1...16 { group.addTask { _ = try? await Trader.call("rest/v1/feature_requests", ["user_id": id, "title": "Ask \(i)"], token) } }
        }
        #expect(try await ann.trader.rows("feature_requests?user_id=eq.\(id)").count == 10)
        await says(412) { _ = try await ann.floor.ask("One more", because: "") }
    }

    @Test(.enabled(if: newer)) func askingTooFast() async throws {
        let ann = try await Person("ann")
        for i in 1...5 { _ = try await ann.floor.ask("Ask \(i)", because: "") }
        await says(429) { _ = try await ann.floor.ask("One more", because: "") }
    }

    @Test func aBlockHidesAll() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo")
        let id = try await ann.floor.ask("Blocked from this", because: "")
        try await ann.floor.show(why: "to get my time back")
        try await ann.floor.add(link: "A book", #require(ShelfLink.address("example.com/book")), .psychology, place: 0)
        #expect(try await bo.floor.extras(of: ann.id)?.links.count == 1)
        try await ann.floor.block(bo.id, on: true)
        #expect(try await need(id, bo) == nil)
        #expect(try await bo.floor.extras(of: ann.id) == nil)
        #expect(try await ann.floor.extras(of: bo.id) == nil)
        #expect(try await bo.trader.rows("resources?user_id=eq.\(ann.id.key)").isEmpty)
        #expect(try await raw("feature_request_votes", ["request_id": id.key, "user_id": bo.id.key], bo).contains("42501"))
    }

    @Test func aWhyIsOnlyOnThePageWhenItIsPutThere() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo")
        ann.phone.store.why = "to pay off the house"
        await ann.phone.settle()
        #expect(try await bo.floor.extras(of: ann.id)?.why == "")
        #expect(try await ann.trader.rows("journal_items").allSatisfy { !"\($0)".contains("the house") }, "It isn’t in the journal’s copy either")
        try await ann.floor.show(why: "to pay off the house")
        #expect(try await bo.floor.extras(of: ann.id)?.why == "to pay off the house")
        #expect(try await ann.trader.rows("profiles?id=eq.\(ann.id.key)&select=goal_text").first?["goal_text"] as? String == "to pay off the house", "The website shows the same one")
        _ = try await raw("profiles?id=eq.\(ann.id.key)", ["goal_text": "mine now"], bo, method: "PATCH")
        #expect(try await ann.floor.extras(of: ann.id)?.why == "to pay off the house")
        try await ann.floor.show(why: "")
        #expect(try await bo.floor.extras(of: ann.id)?.why == "")
    }

    @Test func links() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo")
        try await ann.floor.add(link: "Second", #require(ShelfLink.address("https://www.youtube.com/watch?v=abc&t=1")), .mentorship, place: 1)
        try await ann.floor.add(link: "First", #require(ShelfLink.address("example.com")), .other, place: 0)
        let links = try #require(try await bo.floor.extras(of: ann.id)?.links)
        #expect(links.map(\.title) == ["First", "Second"] && links.map(\.place) == ["example.com", "youtube.com"] && links[1].category == .mentorship)
        try await bo.floor.remove(link: links[0].id)
        #expect(try await bo.floor.extras(of: ann.id)?.links.count == 2)
        // Addresses the website would have taken.
        for bad in ["javascript:alert(1)", "JavaScript://example.com/%0aalert(1)", "data:text/html,x", "https://bank.example@evil.example/", "https://example.com/\"onclick=", "https://example.com/a b", "http://", "file:///etc/passwd", "https://example.com/" + String(repeating: "a", count: 500)] {
            #expect(try await raw("resources", ["user_id": ann.id.key, "title": "x", "url": bad], ann).contains("23514"), "\(bad)")
            #expect(ShelfLink.address(bad) == nil, "\(bad)")
        }
        #expect(try await raw("resources", ["user_id": ann.id.key, "title": "  ", "url": "https://example.com"], ann).contains("23514"))
        #expect(try await raw("resources", ["user_id": ann.id.key, "title": "x", "url": "https://example.com"], bo).contains("42501"))
        try await ann.floor.remove(link: links[0].id)
        #expect(try await bo.floor.extras(of: ann.id)?.links.map(\.title) == ["Second"])
        // Fifty is the most.
        let many = (0..<49).map { ["user_id": ann.id.key, "title": "\($0)", "url": "https://example.com"] }
        if !Self.newer {
            _ = try await raw("resources", many, ann)
            await says(412) { try await ann.floor.add(link: "51", #require(ShelfLink.address("example.com")), .other, place: 0) }
            _ = try await raw("resources?user_id=eq.\(ann.id.key)&title=neq.Second", nil, ann, method: "DELETE")
        }
        // The website reads them like this.
        #expect(try await ann.trader.rows("resources?user_id=eq.\(ann.id.key)&select=*").count == 1)
    }

    @Test func reporting() async throws {
        let ann = try await Person("ann"), bo = try await Person("bo"), cy = try await Person("cy")
        let id = try await ann.floor.ask("Buy my signals", because: "")
        try await ann.floor.add(link: "Signals", #require(ShelfLink.address("example.com")), .other, place: 0)
        let link = try #require(try await bo.floor.extras(of: ann.id)?.links.first)
        try await bo.floor.report(Reported(.need, id, by: ann.id, name: ""), .selling)
        try await bo.floor.report(Reported(.resource, link.id, by: ann.id, name: ""), .selling)
        #expect(try await need(id, bo) == nil)
        #expect(try await bo.floor.extras(of: ann.id)?.links.isEmpty == true)
        #expect(try await need(id, cy) != nil)
        #expect(try await cy.floor.extras(of: ann.id)?.links.count == 1)
        await says(404) { try await bo.floor.report(Reported(.need, UUID(), by: ann.id, name: ""), .other) }
    }
}

/// What earns a badge.
struct BadgeTests {
    private func days(_ count: Int) -> [TradingDay] {
        var day = TradingDay(Date(timeIntervalSince1970: 1_767_000_000)), days: [TradingDay] = []
        for _ in 0..<count { days.insert(day, at: 0); day = day.previous }
        return days
    }
    private func badge(_ kind: Badge.Kind, _ book: Ledger.Book) -> Badge { Badge.all(book).first { $0.kind == kind }! }
    private func closing(_ day: TradingDay, _ kept: Closing.Kept = .kept) -> Closing { Closing(day: day, traded: true, kept: kept, signedAt: day.middle) }

    @Test func nothingYet() {
        let all = Badge.all(Ledger.Book())
        #expect(all.count == 11 && all.allSatisfy { !$0.isEarned && $0.have == 0 && $0.amount == 0 })
    }

    @Test func aBadDayEndsARunButNotABadge() {
        let days = days(9)
        var book = Ledger.Book()
        book.closings = days.enumerated().map { closing($1, $0 == 3 ? .pastLoss : .kept) }
        #expect(badge(.kept5, book).earned == days[8])
        #expect(badge(.kept20, book).have == 5)
        #expect(badge(.kept50, book).have == 8)
        #expect(badge(.closed1, book).earned == days[0])
        book.closings[7].kept = .tooMany
        #expect(badge(.kept5, book).have == 1 && !badge(.kept5, book).isEarned)
        book.closings = days.enumerated().map { closing($1, $0 == 6 ? .sizedUp : .kept) }
        #expect(badge(.kept5, book).earned == days[4], "Earned before the bad day, so it stays")
    }

    /// The log decides, not the answer.
    @Test func sayingSoIsNotEnough() {
        var book = Ledger.Book()
        book.closings = days(5).map { var c = closing($0); c.logged = .pastLoss; return c }
        #expect(badge(.kept5, book).have == 0)
    }

    @Test func walkingAway() {
        let days = days(4)
        var book = Ledger.Book()
        func trade(_ day: TradingDay, _ minute: Double, _ result: Int) { book.trades.append(Trade(at: day.middle.addingTimeInterval(minute * 60), day: day, result: result, market: "MNQ")) }
        book.closings = days.map { closing($0) }
        for day in days { trade(day, 0, -50); trade(day, 5, -50) }
        trade(days[1], 20, 80); trade(days[2], 19, 80)
        #expect(badge(.walked3, book).earned == days[3], "Done for the day, 15 minutes away, 14 minutes away, done for the day")
        book.trades.removeAll { $0.day == days[3] }
        #expect(badge(.walked3, book).have == 2)
    }

    @Test func theRest() {
        let days = days(20)
        var book = Ledger.Book()
        for (i, day) in days.enumerated() {
            var c = closing(day); c.goal = i < 10 ? .did : .mostly; c.note = "wait"
            if i % 5 == 0 { c.traded = false; c.kept = nil; c.waited = i == 0 ? .came : .never }
            book.closings.append(c)
            book.trades.append(Trade(at: day.middle, day: day, result: 10, market: "MNQ", inPlan: i != 0))
        }
        #expect(badge(.didIt10, book).earned == days[9])
        #expect(badge(.satOut3, book).earned == days[15])
        #expect(badge(.notes50, book).have == 20)
        #expect(badge(.plan20, book).have == 19)
        #expect(badge(.closed20, book).earned == days[19])
    }

    @Test func alreadyAsked() {
        let needs = ["Filter my log by session", "Dark mode", "A widget for my stop"].map { Need(id: UUID(), by: UUID(), name: "", title: $0, at: .now) }
        #expect(Need.like("to see my trades by session", in: needs).map(\.title) == ["Filter my log by session"])
        #expect(Need.like("I want trading", in: needs).isEmpty)
    }
}

import Foundation
import Testing

@testable import ThePit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The Floor against a real database: who can see, say and do what.
@MainActor @Suite(.serialized) struct FloorTests {
    /// A trader with a phone, signed in, with a name of their own.
    @MainActor final class Member {
        let trader: Person, phone = Phone(), floor: LiveFloorService
        var id: UUID { trader.id }
        init(_ name: String) async throws {
            trader = try await Person.make()
            floor = LiveFloorService(sync: phone.sync)
            await phone.signIn(trader)
            _ = try await Person.call(
                "rest/v1/profiles?id=eq.\(id.key)",
                ["username": "\(name)_\(id.key.prefix(6))"],
                trader.access,
                method: "PATCH"
            )
        }
        func log(_ result: Int, tag: Trade.Tag? = nil, note: String = "") async -> Trade {
            let trade = Trade(result: result, side: .short, market: "MNQ", inPlan: tag == nil, tag: tag, note: note)
            phone.ledger.add(trade, promise: nil)
            await phone.settle()
            return trade
        }
        func sees(_ id: UUID) async throws -> Bool {
            try await floor.feed(of: nil, following: false, before: nil).contains { $0.id == id }
        }
    }

    private func friends(_ a: Member, _ b: Member) async throws {
        try await a.floor.follow(b.id, on: true)
        try await b.floor.follow(a.id, on: true)
    }

    private func says(_ problem: FloorProblem, _ work: () async throws -> Void) async {
        do {
            try await work()
            Issue.record("It was allowed")
        } catch {
            #expect(error as? FloorProblem == problem)
        }
    }
    private func refused(_ work: () async throws -> Void) async {
        do {
            try await work()
            Issue.record("It was allowed")
        } catch { #expect(error as? FloorProblem == .notAllowed) }
    }

    @Test func aTradeIsSharedAndTakenBack() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let trade = await ann.log(-150, tag: .chased, note: "left without me")
        let ref = FloorItem.Ref(kind: .trade, id: trade.id)
        #expect(try await !bo.sees(trade.id))
        #expect(try await bo.floor.thread(ref) == nil)
        #expect(try await ann.floor.thread(ref)?.item.shared == false)
        try await bo.floor.share(trade: trade.id, on: true)
        #expect(try await !bo.sees(trade.id), "Only its owner can share a trade")
        try await ann.floor.share(trade: trade.id, on: true)
        let item = try #require(try await bo.floor.feed(of: ann.id, following: false, before: nil).first)
        #expect(
            item.sentence.map(\.text) == [
                "I lost", "$150", "short\u{A0}MNQ.", "It was", "not in my plan.", "I", "chased it.",
            ]
        )
        #expect(item.body == "left without me" && item.inPlan == false && item.name.hasPrefix("ann"))
        try await ann.floor.remove(ref)
        #expect(try await !bo.sees(trade.id))
        #expect(ann.phone.ledger.book.trades.count == 1)
    }

    @Test func propsRepliesAndCallouts() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let trade = await ann.log(-150)
        let ref = FloorItem.Ref(kind: .trade, id: trade.id)
        try await ann.floor.share(trade: trade.id, on: true)
        for _ in 1...2 { try await bo.floor.props(ref, on: true) }
        try await bo.floor.callOut(trade: trade.id, .goodLoss, "")
        try await ann.floor.reply(to: ref, "it was there")
        let callout = try #require(try await ann.floor.thread(ref)?.replies.first { $0.kind == .callout })
        try await ann.floor.answer(callout: callout.id, "thanks")
        let thread = try #require(try await bo.floor.thread(ref))
        #expect(thread.item.props == 1 && thread.item.mine && thread.item.replies == 2)
        #expect(FloorThread.order(thread.replies).map(\.kind) == [.callout, .calloutReply, .comment])
        #expect(FloorThread.order(thread.replies)[0].sentence.map(\.text) == ["I call this", "a good loss."])
        try await ann.floor.remove(callout)
        #expect(try await bo.floor.thread(ref)?.replies.count == 3, "Nobody takes back what someone else said")
        try await bo.floor.remove(callout)
        try await bo.floor.props(ref, on: false)
        let after = try #require(try await bo.floor.thread(ref))
        #expect(after.item.props == 0 && !after.item.mine && after.replies.map(\.kind) == [.comment])
    }

    @Test func postsAndTheFeed() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        for n in 1...5 { try await ann.floor.post("No trade is a trade, \(n)", picture: nil) }
        let all = try await bo.floor.feed(of: ann.id, following: false, before: nil)
        #expect(all.map(\.body) == (1...5).reversed().map { "No trade is a trade, \($0)" })
        #expect(try await bo.floor.feed(of: ann.id, following: false, before: all[2].at).count == 2)
        #expect(try await bo.floor.feed(of: nil, following: true, before: nil).isEmpty)
        try await bo.floor.follow(ann.id, on: true)
        #expect(try await bo.floor.feed(of: nil, following: true, before: nil).count == 5)
        try await bo.floor.reply(to: all[0].ref, "true")
        try await bo.floor.props(all[0].ref, on: true)
        let thread = try #require(try await ann.floor.thread(all[0].ref))
        #expect(thread.item.props == 1 && thread.replies.map(\.body) == ["true"])
        try await bo.floor.remove(all[1].ref)
        try await ann.floor.remove(all[0].ref)
        #expect(
            try await bo.floor.feed(of: ann.id, following: false, before: nil).map(\.id) == all.dropFirst().map(\.id)
        )
    }

    @Test func aTraderAndTheirPlan() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        for tag in [nil, nil, Trade.Tag.bored] {
            let trade = await ann.log(-10, tag: tag)
            try await ann.floor.share(trade: trade.id, on: true)
        }
        _ = await ann.log(-999, tag: .chased)
        var me = try await ann.floor.me()
        me.bio = "NY open only"
        me.markets = ["futures"]
        try await ann.floor.save(me)
        var taken = try await bo.floor.me()
        taken.name = me.name
        await says(.alreadyTaken) { try await bo.floor.save(taken) }
        try await bo.floor.follow(ann.id, on: true)
        try await bo.floor.follow(ann.id, on: true)
        let seen = try #require(try await bo.floor.person(ann.id))
        #expect(
            seen.planned == 2 && seen.judged == 3 && seen.followers == 1 && seen.follows == 0
                && seen.bio == "NY open only" && seen.markets == ["futures"] && seen.following && !seen.canWrite
        )
        #expect(try await bo.floor.people(String(ann.id.key.prefix(6)).uppercased(), .all).map(\.id) == [ann.id])
        #expect(try await bo.floor.people("", .mutual).isEmpty)
        try await ann.floor.follow(bo.id, on: true)
        #expect(try await bo.floor.people("", .mutual).map(\.id) == [ann.id])
        #expect(try await ann.floor.me().signed == 0)
        for version in 1...2 { try await ann.floor.sign(version: version) }
        #expect(try await ann.floor.me().signed == 2)
    }

    @Test func chats() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        await refused { _ = try await ann.floor.chat(with: bo.id) }
        try await friends(ann, bo)
        let chat = try await ann.floor.chat(with: bo.id)
        #expect(try await bo.floor.chat(with: ann.id) == chat)
        let first = try await ann.floor.send("  watching Asia high?  ", to: chat)
        #expect(first.body == "watching Asia high?")
        _ = try await bo.floor.send("yes", to: chat)
        #expect(try await ann.floor.messages(in: chat, since: nil).map(\.body) == ["watching Asia high?", "yes"])
        #expect(try await ann.floor.messages(in: chat, since: first.at).first?.id == first.id)
        let list = try await bo.floor.chats()
        #expect(list.map(\.name) == [try await bo.floor.person(ann.id)?.name] && list[0].last?.body == "yes")
        #expect(try await cy.floor.chats().isEmpty)
        #expect(try await cy.floor.messages(in: chat, since: nil).isEmpty)
        await refused { _ = try await cy.floor.send("hello", to: chat) }

        await refused { _ = try await ann.floor.group("NY open", [bo.id, cy.id]) }
        try await friends(ann, cy)
        let group = try await ann.floor.group("NY open", [bo.id, cy.id])
        _ = try await cy.floor.send("flat till 9:45", to: group)
        let seen = try #require(try await bo.floor.chats().first)
        #expect(
            seen.id == group && seen.group && seen.name == "NY open" && Set(seen.people.map(\.id)) == [ann.id, cy.id]
                && seen.last?.body == "flat till 9:45"
        )
    }

    @Test func aBlockHidesBothFromEachOther() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        try await friends(ann, bo)
        try await friends(ann, cy)
        try await friends(bo, cy)
        let chat = try await ann.floor.chat(with: bo.id)
        let group = try await cy.floor.group("All", [ann.id, bo.id])
        _ = try await bo.floor.send("in the group", to: group)
        try await ann.floor.post("from ann", picture: nil)
        try await bo.floor.post("from bo", picture: nil)
        try await cy.floor.post("from cy", picture: nil)
        let byAnn = try #require(try await bo.floor.feed(of: ann.id, following: false, before: nil).first)
        let byCy = try #require(try await bo.floor.feed(of: cy.id, following: false, before: nil).first)
        try await bo.floor.reply(to: byCy.ref, "bo was here")

        try await ann.floor.block(bo.id, on: true)
        for (a, b) in [(ann, bo), (bo, ann)] {
            #expect(try await a.floor.feed(of: b.id, following: false, before: nil).isEmpty)
            #expect(try await !a.floor.people("", .all).contains { $0.id == b.id })
            #expect(try await !a.floor.chats().contains { $0.id == chat })
            await refused { try await a.floor.follow(b.id, on: true) }
            await refused { _ = try await a.floor.send("hello?", to: chat) }
        }
        await refused { try await bo.floor.reply(to: byAnn.ref, "still here") }
        await refused { try await bo.floor.props(byAnn.ref, on: true) }
        #expect(try await ann.floor.messages(in: group, since: nil).isEmpty)
        #expect(try await cy.floor.messages(in: group, since: nil).count == 1)
        #expect(try await ann.floor.thread(byCy.ref)?.replies.isEmpty == true)
        #expect(try await bo.floor.person(ann.id) == nil)
        #expect(try await ann.floor.person(bo.id)?.blocked == true)
        #expect(try await ann.floor.people("", .blocked).map(\.id) == [bo.id])
        try await bo.floor.block(ann.id, on: false)
        #expect(try await bo.floor.person(ann.id) == nil, "Only the one who blocked can undo it")
        try await ann.floor.block(bo.id, on: false)
        #expect(try await bo.floor.person(ann.id)?.following == false)
        #expect(try await bo.sees(byAnn.id))
    }

    @Test(.enabled(if: newer)) func leavingAGroup() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        try await friends(ann, bo)
        try await friends(ann, cy)
        try await friends(bo, cy)
        let group = try await ann.floor.group("All", [bo.id, cy.id])
        #expect(try await ann.floor.chats().first?.mine == true)
        #expect(try await bo.floor.chats().first?.mine == false)
        try await cy.floor.take(bo.id, outOf: group)
        #expect(try await bo.floor.chats().count == 1, "Only whoever made the group can take someone out")
        try await bo.floor.take(bo.id, outOf: group)
        #expect(try await bo.floor.chats().isEmpty)
        try await ann.floor.take(cy.id, outOf: group)
        #expect(try await cy.floor.chats().isEmpty)
        await refused { _ = try await cy.floor.send("hello?", to: group) }
    }

    @Test func nobodyCanAskWhoBlockedThem() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        try await friends(ann, bo)
        let chat = try await ann.floor.chat(with: bo.id)
        for (function, row) in [
            ("is_hidden", ["other": ann.id.key]), ("chat_peer", ["room": chat.key]), ("hidden_people", [:]),
        ] {
            for who in [cy.trader.access, nil] {
                let answer = try await Person.call("rest/v1/rpc/\(function)", row, who)
                #expect(String(decoding: answer, as: UTF8.self).contains("PGRST202"))
            }
        }
    }

    @Test func theFilter() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await friends(ann, bo)
        let chat = try await ann.floor.chat(with: bo.id)
        for words in ["go kill yourself", "k.y.s? no: KYS", "K1ll   y0urself!!"] {
            await says(.wordNotAllowed) { try await ann.floor.post(words, picture: nil) }
            await says(.wordNotAllowed) { _ = try await ann.floor.send(words, to: chat) }
            var me = try await ann.floor.me()
            me.bio = words
            await says(.wordNotAllowed) { try await ann.floor.save(me) }
        }
        // A group's title and notes reach everyone in it too.
        await says(.wordNotAllowed) { _ = try await ann.floor.group("kys", [bo.id]) }
        let group = try await ann.floor.group("Fine", [bo.id])
        for row in [["title": "kys"], ["notes": "kys"]] {
            let answer = try await Person.call(
                "rest/v1/live_rooms?id=eq.\(group.key)",
                row,
                ann.trader.access,
                method: "PATCH"
            )
            #expect(String(decoding: answer, as: UTF8.self).contains("PT422"))
        }
        for words in [
            "I killed it on $NQ today", "Be kind to yourself", "4 of 5 days, $1,500", "Scunthorpe skyscraper",
        ] { try await ann.floor.post(words, picture: nil) }
        // A private note is the trader's own business. Sharing it isn't.
        let trade = await ann.log(-50, note: "kys")
        #expect(try await ann.trader.rows("entries?id=eq.\(trade.id.key)").count == 1)
        await says(.wordNotAllowed) { try await ann.floor.share(trade: trade.id, on: true) }
    }

    @Test func reportsAndBans() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        let cy = try await Member("cy")
        try await bo.floor.post("buy my signals", picture: nil)
        let post = try #require(try await ann.floor.feed(of: bo.id, following: false, before: nil).first)
        for _ in 1...2 { try await ann.floor.report(Reported(post), .selling) }
        #expect(try await !ann.sees(post.id))
        #expect(try await cy.sees(post.id))
        #expect(try await ann.trader.rows("reports?select=kind,target_id").count == 1)
        #expect(try await ann.trader.rows("reports?select=copy").isEmpty)
        #expect(try await bo.trader.rows("reports?select=kind").isEmpty)
        let hidden = await cy.log(-5, note: "private")
        await says(.notThere) { try await ann.floor.report(Reported(.trade, hidden.id, by: cy.id, name: ""), .other) }
        let blocked = try await Person.call("rest/v1/rpc/handle_report", ["report": UUID().key], ann.trader.access)
        #expect(String(decoding: blocked, as: UTF8.self).contains("42501"))
        #expect(try await ann.trader.rows("floor_bans").isEmpty)
        #expect(try await ann.trader.rows("floor_words").isEmpty)
    }

    /// What the website already does still works, and a visitor still sees nothing new.
    @Test func theWebsiteStillWorks() async throws {
        let ann = try await Member("ann")
        let bo = try await Member("bo")
        try await ann.floor.post("hello", picture: nil)
        #expect(
            try await bo.trader.rows("posts?user_id=eq.\(ann.id.key)&select=*,post_reactions(type,user_id)").count == 1
        )
        #expect(try await bo.trader.rows("posts?user_id=eq.\(ann.id.key)", visitor: true).count == 1)
        let feed = try await Person.call("rest/v1/rpc/floor_feed", [String: String](), nil)
        #expect(String(decoding: feed, as: UTF8.self).contains("42501"))
        #expect(try await bo.trader.rows("blocks", visitor: true).isEmpty)
    }

    private nonisolated static let newer = ProcessInfo.processInfo.environment["NEWER"] == "yes"

    @Test(.enabled(if: newer)) func pictures() async throws {
        let (a, b) = (try await Member("ann"), try await Member("ben"))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0] + Array("not much of a picture".utf8))
        try await a.floor.save(photo: jpeg)
        let photo = try #require(try await b.floor.person(a.id)?.photo)
        #expect(try await URLSession.shared.data(from: #require(URL(string: photo))).0 == jpeg)
        // The same face beside what they say and in the list of chats.
        try await friends(a, b)
        _ = try await b.floor.chat(with: a.id)
        #expect(try await b.floor.chats().first?.photo == photo)
        let trade = await b.log(-50)
        let ref = FloorItem.Ref(kind: .trade, id: trade.id)
        try await b.floor.share(trade: trade.id, on: true)
        try await a.floor.reply(to: ref, "same here")
        #expect(try await b.floor.thread(ref)?.replies.first?.photo == photo)
        try await a.floor.post("", picture: jpeg)
        let post = try #require(try await b.floor.feed(of: a.id, following: false, before: nil).first)
        #expect(try await URLSession.shared.data(from: #require(post.chart)).0 == jpeg)
    }

    @Test(.enabled(if: newer)) func unfollowingEndsWriting() async throws {
        let (a, b) = (try await Member("dot"), try await Member("eli"))
        try await friends(a, b)
        let chat = try await a.floor.chat(with: b.id)
        #expect(try await b.floor.chat(with: a.id) == chat)
        _ = try await a.floor.send("Morning", to: chat)
        try await b.floor.follow(a.id, on: false)
        await refused { _ = try await a.floor.send("Still there?", to: chat) }
        #expect(try await a.floor.messages(in: chat, since: nil).map(\.body) == ["Morning"])
        #expect(try await a.floor.person(b.id)?.canWrite == false)
    }

    @Test func onlyOurOwnPicturesLoad() {
        Pictures.server = URL(string: "https://pit.example")
        defer { Pictures.server = Phone().sync.server?.address }
        #expect(Pictures.url("https://pit.example/storage/v1/object/public/avatars/a.jpg") != nil)
        for other in [
            "https://elsewhere.example/a.jpg", "https://pit.example.evil.example/storage/v1/object/public/a.jpg",
            "https://pit.example/storage/v1/object/public/../../x", "", nil,
        ] { #expect(Pictures.url(other) == nil) }
    }

    @Test(.enabled(if: newer)) func postingTooFast() async throws {
        let a = try await Member("cal")
        for i in 1...10 { try await a.floor.post("Post \(i)", picture: nil) }
        await says(.tooFast) { try await a.floor.post("One more", picture: nil) }
    }
}

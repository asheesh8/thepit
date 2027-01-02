import Foundation
import Testing

@testable import ThePit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A connection that carries no sound. It behaves like WebRTC about whose turn it is to speak, and connects once both
/// sides agree.
@MainActor final class PretendPeer: Peer {
    static var wires: [String: PretendPeer] = [:]
    let key = UUID().uuidString
    let news: @MainActor (PeerNews) -> Void
    var settled = true, state = PeerState.connecting, brought = false, open = false
    init(_ news: @escaping @MainActor (PeerNews) -> Void) { self.news = news }
    private var sdp: String { "v=0\r\na=fingerprint:sha-256 \(key)\r\n" }
    func offer() async throws -> Signal.Session {
        settled = false
        return .init(type: "offer", sdp: sdp)
    }
    func answer() async throws -> Signal.Session {
        settled = true
        connect()
        return .init(type: "answer", sdp: sdp)
    }
    func take(_ session: Signal.Session) async throws {
        if session.type == "answer" {
            settled = true
            connect()
        } else {
            settled = false
        }
    }
    func add(_ ice: Signal.Ice) async throws {}
    func bring() {
        if !brought {
            brought = true
            let news = news
            if settled { Task { news(.wantsOffer) } }
        }
    }
    func restart() {}
    func close() { state = .closed }
    private func connect() {
        guard state != .connected else { return }
        state = .connected
        let news = news
        Task { news(.state(.connected)) }
    }
}

@MainActor final class PretendSound: Sound {
    var muted = false, loud = false
    var onScreens: (Set<String>) -> Void = { _ in }
    func peer(_ id: String, _ news: @escaping @MainActor (PeerNews) -> Void) -> any Peer { PretendPeer(news) }
    func show(_ on: Bool) -> Bool { true }
    func share(_ on: Bool) -> String { "screen" }
    func screen(_ id: String, _ stream: String, _ on: Bool) { onScreens(on ? [id] : []) }
    func forget(_ id: String) {}
    func audio(_ on: Bool) {}
    func ringing(_ on: Bool) {}
    func stop() {}
}

@MainActor final class PretendBell: Bell {
    var rang: [Calls.Call] = [], ended: [BellEnd] = []
    var rings: Bool { true }
    func hand(to calls: Calls) {}
    func ring(_ call: Calls.Call) async -> Bool {
        rang.append(call)
        return true
    }
    func started(_ call: Calls.Call) {}
    func answered(_ call: Calls.Call) {}
    func connected(_ call: Calls.Call) {}
    func muted(_ call: Calls.Call) {}
    func use(_ sound: any Sound) {}
    func end(_ id: UUID, _ why: BellEnd) { ended.append(why) }
}

/// A phone that is signed in and can be called.
@MainActor final class Caller {
    let phone = Phone(), trader: Person, bell = PretendBell(), calls: Calls
    var me: String { trader.id.uuidString.lowercased() }

    init(_ trader: Person, ring: Double = 6, beat: Duration = .seconds(2)) async {
        self.trader = trader
        await phone.signIn(trader)
        let sync = phone.sync
        let server = phone.sync.server!
        let live = Live(address: server.address, key: server.key, beat: beat, dial: TestSocket.dial) {
            try await sync.asking { _, session in session.access }
        }
        calls = Calls(
            sync: sync,
            tools: .init(microphone: { true }, camera: { true }, media: { _ in PretendSound() }, bell: bell),
            live: live,
            patience: (ring, 6, 3, 30)
        )
        calls.listen()
        try? await Task.sleep(for: .milliseconds(700))
    }
}

@MainActor private func until(_ seconds: Double = 8, _ done: () -> Bool) async -> Bool {
    for _ in 0..<Int(seconds * 20) {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return done()
}

private func talking(_ calls: Calls) async -> Bool {
    await MainActor.run { if case .talking = calls.call?.stage { true } else { false } }
}

/// Two traders who share a direct message, and that room.
@MainActor private func friends() async throws -> (Person, Person, UUID) {
    let a = try await Person.make()
    let b = try await Person.make()
    let room = UUID()
    for (x, y) in [(a, b), (b, a)] {
        _ = try await Person.call(
            "rest/v1/follows",
            ["follower_id": x.id.uuidString, "following_id": y.id.uuidString],
            x.access
        )
    }
    _ = try await Person.call(
        "rest/v1/live_rooms",
        [
            "id": room.uuidString, "host_id": a.id.uuidString, "dm_peer_id": b.id.uuidString, "title": "DM",
            "room_type": "dm", "is_public": false,
        ] as [String: Any],
        a.access
    )
    return (a, b, room)
}

@MainActor @Suite(.serialized) struct CallTests {
    private func room(_ id: UUID, for caller: Caller) async throws -> Room {
        try #require(try await caller.phone.sync.asking { try await $0.room(id, $1) })
    }

    @Test func callAnswerAndHangUp() async throws {
        let (a, b, id) = try await friends()
        let one = await Caller(a)
        let two = await Caller(b)
        await one.calls.start(try await room(id, for: one))
        #expect(one.calls.call?.stage == .ringing)
        #expect(await until { !two.bell.rang.isEmpty })
        #expect(two.bell.rang.first?.room.other == one.me)
        await two.calls.answer()
        #expect(await until { if case .talking = one.calls.call?.stage { true } else { false } })
        #expect(await until { if case .talking = two.calls.call?.stage { true } else { false } })
        one.calls.hangUp()
        #expect(one.calls.call == nil)
        #expect(
            await until { if case .ended(let why) = two.calls.call?.stage { why.hasSuffix("hung up.") } else { false } }
        )
    }

    @Test func otherWayRound() async throws {
        // Whoever's id comes first makes the offer, so both directions are worth a try.
        let (a, b, id) = try await friends()
        let one = await Caller(a)
        let two = await Caller(b)
        await two.calls.start(try await room(id, for: two))
        #expect(await until { !one.bell.rang.isEmpty })
        await one.calls.answer()
        #expect(await until { if case .talking = two.calls.call?.stage { true } else { false } })
        #expect(await until { if case .talking = one.calls.call?.stage { true } else { false } })
        one.calls.hangUp()
        two.calls.hangUp()
    }

    @Test func declineGiveUpAndNoAnswer() async throws {
        let (a, b, id) = try await friends()
        let one = await Caller(a)
        let two = await Caller(b, ring: 20)
        let chat = try await room(id, for: one)
        await one.calls.start(chat)
        #expect(await until { two.calls.call?.stage == .incoming })
        try await Task.sleep(for: .milliseconds(500))
        two.calls.decline()
        #expect(
            await until {
                if case .ended(let why) = one.calls.call?.stage { why.hasSuffix("can’t talk now.") } else { false }
            }
        )
        #expect(two.calls.call == nil)

        await one.calls.start(chat)
        #expect(await until { two.calls.call?.stage == .incoming })
        try await Task.sleep(for: .seconds(1))
        one.calls.hangUp()
        #expect(
            await until {
                if case .ended(let why) = two.calls.call?.stage { why.hasPrefix("Missed a call") } else { false }
            }
        )

        two.calls.dismiss()
        await one.calls.start(chat)
        #expect(await until(9) { one.calls.call?.stage == .ended("No answer.") })
    }

    @Test func strangersCantRingOrListen() async throws {
        let (a, b, id) = try await friends()
        // The server takes its time to say no, and says nothing else meanwhile.
        let stranger = await Caller(try await Person.make(), beat: .seconds(20))
        let two = await Caller(b)
        #expect(try await stranger.phone.sync.asking { try await $0.room(id, $1) } == nil)
        // The broadcast address answers "accepted" either way; what counts is that nothing rings.
        let fake = Room(id: id, name: "x", other: two.me)
        try? await stranger.phone.sync.asking { try await $0.ring(two.me, fake, as: "@liar", $1) }
        try await Task.sleep(for: .seconds(1))
        #expect(two.bell.rang.isEmpty)
        let ear = stranger.calls.live!.join("call:\(id.uuidString.lowercased())")
        #expect(await until(15) { ear.refused })
        // A friend's invitation to a room that isn't ours doesn't ring either.
        let one = await Caller(a)
        try await one.phone.sync.asking {
            try await $0.ring(two.me, Room(id: UUID(), name: "x", other: two.me), as: "@a", $1)
        }
        try await Task.sleep(for: .seconds(1))
        #expect(two.bell.rang.isEmpty)
    }

    @Test func aDroppedLineComesBack() async throws {
        let (a, b, id) = try await friends()
        let one = await Caller(a)
        let two = await Caller(b)
        TestSocket.cut()
        #expect(await until { one.calls.live!.connected && two.calls.live!.connected })
        try await Task.sleep(for: .seconds(1))
        await one.calls.start(try await room(id, for: one))
        #expect(await until { !two.bell.rang.isEmpty })
        await two.calls.answer()
        #expect(await until { if case .talking = one.calls.call?.stage { true } else { false } })
        // The signals drop in the middle of a call, and the call goes on.
        TestSocket.cut()
        try await Task.sleep(for: .seconds(4))
        #expect(await talking(one.calls))
        #expect(await talking(two.calls))
        one.calls.hangUp()
        #expect(await until { if case .ended = two.calls.call?.stage { true } else { false } })
    }

    @Test func aGroupOfThree() async throws {
        let all = [try await Person.make(), try await Person.make(), try await Person.make()]
        let id = UUID()
        for friend in all.dropFirst() {
            for (x, y) in [(all[0], friend), (friend, all[0])] {
                _ = try await Person.call(
                    "rest/v1/follows",
                    ["follower_id": x.id.uuidString, "following_id": y.id.uuidString],
                    x.access
                )
            }
        }
        _ = try await Person.call(
            "rest/v1/live_rooms",
            [
                "id": id.uuidString, "host_id": all[0].id.uuidString, "title": "Night desk", "room_type": "group",
                "is_public": false,
            ] as [String: Any],
            all[0].access
        )
        _ = try await Person.call(
            "rest/v1/live_room_members",
            all.map { ["room_id": id.uuidString, "user_id": $0.id.uuidString] },
            all[0].access
        )
        var callers: [Caller] = []
        for trader in all { callers.append(await Caller(trader)) }
        for caller in callers { await caller.calls.start(try await room(id, for: caller)) }
        for caller in callers {
            #expect(await until { if case .talking = caller.calls.call?.stage { true } else { false } })
            #expect(await until { caller.calls.people.count == 3 })
        }
        callers[0].calls.hangUp()
        #expect(await until { callers[1].calls.people.count == 2 })
        #expect(await talking(callers[1].calls))
        callers[1].calls.hangUp()
        callers[2].calls.hangUp()

        // One and two stay out of each other's way, and both still talk with the host.
        _ = try await Person.call(
            "rest/v1/blocks",
            ["blocker_id": all[1].id.uuidString, "blocked_id": all[2].id.uuidString],
            all[1].access
        )
        for caller in callers {
            caller.calls.dismiss()
            await caller.calls.start(try await room(id, for: caller))
        }
        for caller in callers {
            #expect(await until { if case .talking = caller.calls.call?.stage { true } else { false } })
        }
        try await Task.sleep(for: .seconds(1))
        #expect(callers[1].calls.people == [callers[0].me, callers[1].me])
        #expect(callers[0].calls.people.count == 3)
        // Blocked in the middle of a call.
        callers[1].calls.shut(out: all[0].id)
        #expect(callers[1].calls.people == [callers[1].me])
        for caller in callers { caller.calls.hangUp() }
    }

    @Test func peopleIBlockedGetNoConnection() async throws {
        var said: [Signal] = []
        var made: [String] = []
        let line = CallLine(
            me: "b",
            send: { said.append($0) },
            make: { id, news in
                made.append(id)
                return PretendPeer(news)
            }
        )
        line.shut(out: ["a", "c"])
        line.see(["a", "b", "c", "d"])
        line.hear(Signal(from: "a", .ready))
        line.hear(Signal(from: "a", to: "b", .offer(.init(type: "offer", sdp: "a=fingerprint:x"))))
        line.hear(Signal(from: "c", .ready))
        await line.idle()
        #expect(made == ["d"])
        line.shut(out: ["d"])
        #expect(line.peers.isEmpty && said.contains(Signal(from: "b", to: "d", .left)))
    }

    @Test func onlyPeopleWhoFollowEachOtherCanCall() async throws {
        let (a, b, id) = try await friends()
        let one = await Caller(a)
        let room = try await room(id, for: one)
        _ = try await Person.call("rest/v1/follows?follower_id=eq.\(b.id.uuidString)", nil, b.access, method: "DELETE")
        await one.calls.start(room)
        if case .ended(let why)? = one.calls.call?.stage {
            #expect(why.contains("follow each other"))
        } else {
            Issue.record("The call went on")
        }
    }

    @Test func aGroupKeepsNotesTogether() async throws {
        let (a, b, _) = try await friends()
        let stranger = try await Person.make()
        let group = UUID()
        _ = try await Person.call(
            "rest/v1/live_rooms",
            [
                "id": group.uuidString, "host_id": a.id.uuidString, "title": "Night desk", "room_type": "group",
                "is_public": false,
            ] as [String: Any],
            a.access
        )
        _ = try await Person.call(
            "rest/v1/live_room_members",
            [a, b].map { ["room_id": group.uuidString, "user_id": $0.id.uuidString] },
            a.access
        )
        let one = await Caller(a)
        let two = await Caller(b)
        let three = await Caller(stranger)
        #expect(
            try await one.phone.sync.asking { try await $0.save(sharedNotes: "Asia low", over: "", in: group, $1) }
                == nil
        )
        // The other one had them open since before.
        #expect(
            try await two.phone.sync.asking { try await $0.save(sharedNotes: "London high", over: "", in: group, $1) }
                == "Asia low"
        )
        #expect(
            try await two.phone.sync.asking {
                try await $0.save(sharedNotes: "Asia low, London high", over: "Asia low", in: group, $1)
            } == nil
        )
        #expect(try await one.phone.sync.asking { try await $0.sharedNotes(group, $1) } == "Asia low, London high")
        await #expect(throws: Server.Failure.self) {
            try await three.phone.sync.asking { try await $0.sharedNotes(group, $1) }
        }
    }

    @Test func newMessagesArriveLive() async throws {
        let (a, b, id) = try await friends()
        let two = await Caller(b)
        var rows: [String] = []
        let ear = two.calls.live!.join("messages:all", isPrivate: false, table: "live_room_messages")
        ear.onRow = { rows.append($0["body"] as? String ?? "") }
        #expect(await until { ear.joined })
        // On a server that has only just started, the first of these takes a few seconds to begin.
        try await Task.sleep(for: .seconds(6))
        _ = try await Person.call(
            "rest/v1/live_room_messages",
            ["room_id": id.uuidString, "user_id": a.id.uuidString, "body": "took the sweep"],
            a.access
        )
        #expect(await until { rows == ["took the sweep"] })
    }
}

@MainActor @Suite(.serialized) struct NoticeTests {
    @Test func theListShowsWhatOthersDid() async throws {
        let (a, b, _) = try await friends()
        let entry = UUID()
        let post = UUID()
        _ = try await Person.call(
            "rest/v1/entries",
            ["id": entry.uuidString, "user_id": a.id.uuidString, "symbol": "MNQ", "is_public": true] as [String: Any],
            a.access
        )
        _ = try await Person.call(
            "rest/v1/posts",
            ["id": post.uuidString, "user_id": a.id.uuidString, "body": "flat"],
            a.access
        )
        for person in [a, b] {
            _ = try await Person.call(
                "rest/v1/reactions",
                ["entry_id": entry.uuidString, "user_id": person.id.uuidString, "type": "props"],
                person.access
            )
        }
        _ = try await Person.call(
            "rest/v1/post_comments",
            ["post_id": post.uuidString, "user_id": b.id.uuidString, "body": "good call"],
            b.access
        )
        let phone = Phone()
        await phone.signIn(a)
        let notices = try await phone.sync.asking { try await $0.notices($1) }
        #expect(Set(notices.map(\.kind)) == [.follow, .props, .comment] && notices.count == 3)
        #expect(notices.first { $0.kind == .props }?.deed == "gave my MNQ trade props")
        #expect(notices.first { $0.kind == .comment }?.words == "good call")
        let other = Phone()
        await other.signIn(b)
        #expect(try await other.sync.asking { try await $0.notices($1) }.map(\.kind) == [.follow])
        _ = try await Person.call(
            "rest/v1/blocks",
            ["blocker_id": a.id.uuidString, "blocked_id": b.id.uuidString],
            a.access
        )
        #expect(
            try await phone.sync.asking { try await $0.notices($1) }.isEmpty,
            "Nothing from someone I blocked, also from before"
        )
    }

    @Test func whatIsNewAndWhatGoesTogether() async throws {
        let (a, b, _) = try await friends()
        let c = try await Person.make()
        let entry = UUID()
        _ = try await Person.call(
            "rest/v1/entries",
            ["id": entry.uuidString, "user_id": a.id.uuidString, "symbol": "MNQ", "is_public": true] as [String: Any],
            a.access
        )
        for person in [b, c] {
            _ = try await Person.call(
                "rest/v1/reactions",
                ["entry_id": entry.uuidString, "user_id": person.id.uuidString, "type": "props"],
                person.access
            )
        }
        let phone = Phone()
        let book = NoticeBook(sync: phone.sync, defaults: phone.defaults)
        await phone.signIn(a)
        await book.load()
        #expect(book.new().count == 3)
        let lines = NoticeLine.lines(book.notices ?? [])
        #expect(lines.count == 2 && lines.first { $0.notice.kind == .props }?.others == 1)
        book.look()
        #expect(book.new().isEmpty)
        // Opened again, it still knows.
        let again = NoticeBook(sync: phone.sync, defaults: phone.defaults)
        _ = try await Person.call(
            "rest/v1/comments",
            ["entry_id": entry.uuidString, "user_id": c.id.uuidString, "body": "nice"],
            c.access
        )
        await again.load()
        #expect(again.new().map(\.kind) == [.comment])
    }

    @Test func signingOutWithoutAConnectionIsFinishedLater() async throws {
        let a = try await Person.make()
        let phone = Phone()
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        await phone.signIn(a)
        let server = phone.sync.server!
        let session = phone.sync.session!
        _ = try await Person.call(
            "rest/v1/rpc/register_device",
            ["p_token": token, "p_kind": "alert", "p_platform": "ios", "p_app": "com.example.pit"],
            a.access
        )
        phone.wire.down = true
        let left = await Goodbye(session: session, addresses: [token]).said(to: server)
        #expect(left?.addresses == [token])
        phone.wire.down = false
        // An hour or more later, when the sign-in has to be renewed first.
        var later = try #require(left)
        later.session.until = .distantPast
        later.session.access = "old"
        #expect(await later.said(to: server) == nil)
        // The sign-in itself is over too.
        await #expect(throws: Server.Failure.refused) { try await server.refresh(session) }
    }
}

import Foundation

/// Where the Floor comes from: ThePit's server, or made-up people for trying the app out.
@MainActor protocol FloorService: AnyObject {
    /// Someone is signed in.
    var isOpen: Bool { get }
    /// Everyone here is made up.
    var isPretend: Bool { get }
    var communityNeeds: CommunityNeedsService { get }
    var profileDetails: ProfileDetailsService { get }

    func me() async throws -> FloorMe
    func sign(version: Int) async throws
    func feed(of person: UUID?, following: Bool, before: Date?) async throws -> [FloorItem]
    func thread(_ ref: FloorItem.Ref) async throws -> FloorThread?
    func props(_ ref: FloorItem.Ref, on: Bool) async throws
    func post(_ body: String, picture: Data?) async throws
    func remove(_ ref: FloorItem.Ref) async throws
    func share(trade: UUID, on: Bool) async throws
    func reply(to ref: FloorItem.Ref, _ body: String) async throws
    func callOut(trade: UUID, _ what: Callout, _ body: String) async throws
    func answer(callout: UUID, _ body: String) async throws
    func remove(_ reply: FloorReply) async throws
    func person(_ id: UUID) async throws -> FloorPerson?
    func people(_ search: String, _ relation: Relation) async throws -> [FloorPerson]
    func follow(_ id: UUID, on: Bool) async throws
    func block(_ id: UUID, on: Bool) async throws
    func report(_ what: Reported, _ reason: ReportReason) async throws
    func save(_ me: FloorMe) async throws
    /// A JPEG, already small.
    func save(photo: Data) async throws
    func chats() async throws -> [FloorChat]
    func messages(in chat: UUID, since: Date?) async throws -> [FloorMessage]
    func send(_ body: String, to chat: UUID) async throws -> FloorMessage
    func chat(with person: UUID) async throws -> UUID
    func group(_ title: String, _ people: [UUID]) async throws -> UUID
    /// Takes someone out of a group: the trader themselves, or anyone in a group they made.
    func take(_ person: UUID, outOf chat: UUID) async throws
}

/// Why something on the Floor didn't work. The server answers in numbers, and this gives each one a name.
enum FloorProblem: Error, Equatable {
    case noConnection
    /// Signed out, blocked, or never allowed to do it.
    case notAllowed
    case notThere
    /// A username someone else has, or a report this trader already sent.
    case alreadyTaken
    case wordNotAllowed
    case bannedFromPosting
    case tooFast
    /// Ten requests are waiting already, or there are fifty links.
    case tooMany
    /// Nothing the trader can do about it.
    case unexpected

    init(_ error: Error) {
        switch error {
        case let problem as FloorProblem: self = problem
        case Server.Failure.unreachable: self = .noConnection
        case Server.Failure.refused: self = .notAllowed
        case Server.Failure.notThere: self = .notThere
        case Server.Failure.turnedDown(let status, _): self.init(status: status)
        default: self = .unexpected
        }
    }

    /// 412, 422 and 423 are chosen in docs/supabase, in floor.sql and floor-extras.sql. The others mean what they
    /// always do on the web.
    private init(status: Int) {
        switch status {
        case 404: self = .notThere
        case 409: self = .alreadyTaken
        case 412: self = .tooMany
        case 422: self = .wordNotAllowed
        case 423: self = .bannedFromPosting
        case 429: self = .tooFast
        default: self = .unexpected
        }
    }
}

enum Relation: String { case all, mutual, blocked }

/// The real Floor. Everything goes through the trader's own sign-in, and the database decides what they may see.
@MainActor final class LiveFloorService: FloorService {
    private let sync: Sync
    init(sync: Sync) {
        self.sync = sync
        Pictures.server = sync.server?.address
    }

    var isOpen: Bool { sync.isOn }
    var isPretend: Bool { false }

    func me() async throws -> FloorMe {
        guard let me: FloorMe = try await call("floor_me") else { throw FloorProblem.notThere }
        return me
    }
    func sign(version: Int) async throws {
        try await write(
            "floor_rules_signed?on_conflict=user_id",
            ["version": version],
            prefer: "resolution=merge-duplicates"
        )
    }

    func feed(of person: UUID?, following: Bool, before: Date?) async throws -> [FloorItem] {
        try await call("floor_feed", ["who": person?.key, "following": following, "before": before?.ms]) ?? []
    }
    func thread(_ ref: FloorItem.Ref) async throws -> FloorThread? {
        try await call("floor_item", ["kind": ref.kind.rawValue, "id": ref.id.key])
    }

    func props(_ ref: FloorItem.Ref, on: Bool) async throws {
        let (table, column) = ref.kind == .trade ? ("reactions", "entry_id") : ("post_reactions", "post_id")
        let me = try mine()
        if on {
            try await write(
                "\(table)?on_conflict=\(column),user_id",
                [column: ref.id.key, "user_id": me, "type": "props"],
                prefer: "resolution=merge-duplicates"
            )
        } else {
            try await write("\(table)?\(column)=eq.\(ref.id.key)&user_id=eq.\(me)", method: "DELETE")
        }
    }
    func post(_ body: String, picture: Data?) async throws {
        var row = ["user_id": try mine(), "body": body]
        if let picture { row["media_url"] = try await upload(picture, to: "charts/posts/\(mine())/\(UUID().key).jpg") }
        try await write("posts", row)
    }
    func remove(_ ref: FloorItem.Ref) async throws {
        if ref.kind == .trade {
            try await share(trade: ref.id, on: false)
        } else {
            try await write("posts?id=eq.\(ref.id.key)", method: "DELETE")
        }
    }
    func share(trade: UUID, on: Bool) async throws {
        try await write("entries?id=eq.\(trade.key)&user_id=eq.\(mine())", ["is_public": on], method: "PATCH")
    }

    func reply(to ref: FloorItem.Ref, _ body: String) async throws {
        try await write(
            ref.kind == .trade ? "comments" : "post_comments",
            [ref.kind == .trade ? "entry_id" : "post_id": ref.id.key, "user_id": mine(), "body": body]
        )
    }
    func callOut(trade: UUID, _ what: Callout, _ body: String) async throws {
        try await write(
            "callout_threads",
            ["entry_id": trade.key, "user_id": mine(), "reason": what.rawValue, "body": body]
        )
    }
    func answer(callout: UUID, _ body: String) async throws {
        try await write("callout_replies", ["thread_id": callout.key, "user_id": mine(), "body": body])
    }
    func remove(_ reply: FloorReply) async throws {
        let table =
            switch reply.kind {
            case .comment: "comments"
            case .postComment: "post_comments"
            case .callout: "callout_threads"
            case .calloutReply: "callout_replies"
            }
        try await write("\(table)?id=eq.\(reply.id.key)", method: "DELETE")
    }

    func person(_ id: UUID) async throws -> FloorPerson? { try await call("floor_person", ["who": id.key]) }
    func people(_ search: String, _ relation: Relation) async throws -> [FloorPerson] {
        try await call("floor_people", ["search": search, "relation": relation.rawValue]) ?? []
    }
    func follow(_ id: UUID, on: Bool) async throws {
        let me = try mine()
        if on {
            try await write(
                "follows?on_conflict=follower_id,following_id",
                ["follower_id": me, "following_id": id.key],
                prefer: "resolution=ignore-duplicates"
            )
        } else {
            try await write("follows?follower_id=eq.\(me)&following_id=eq.\(id.key)", method: "DELETE")
        }
    }
    func block(_ id: UUID, on: Bool) async throws {
        if on {
            try await write(
                "blocks?on_conflict=blocker_id,blocked_id",
                ["blocked_id": id.key],
                prefer: "resolution=ignore-duplicates"
            )
        } else {
            try await write("blocks?blocked_id=eq.\(id.key)", method: "DELETE")
        }
    }
    func report(_ what: Reported, _ reason: ReportReason) async throws {
        // Reporting the same thing twice is fine.
        do {
            try await write(
                "reports",
                ["kind": what.kind.rawValue, "target_id": what.id.key, "reason": reason.rawValue]
            )
        } catch FloorProblem.alreadyTaken {}
    }
    func save(_ me: FloorMe) async throws {
        try await write(
            "profiles?id=eq.\(mine())",
            ["username": me.name, "bio": me.bio, "trading_categories": me.markets],
            method: "PATCH"
        )
    }
    func save(photo: Data) async throws {
        let address = try await upload(photo, to: "avatars/\(mine())/avatar-\(Int(Date.now.timeIntervalSince1970)).jpg")
        try await write("profiles?id=eq.\(mine())", ["avatar_url": address], method: "PATCH")
    }

    func chats() async throws -> [FloorChat] { try await call("floor_chats") ?? [] }
    func messages(in chat: UUID, since: Date?) async throws -> [FloorMessage] {
        try await call("floor_messages", ["room": chat.key, "since": since?.ms]) ?? []
    }
    func send(_ body: String, to chat: UUID) async throws -> FloorMessage {
        guard let message: FloorMessage = try await call("floor_say", ["room": chat.key, "body": body]) else {
            throw FloorProblem.unexpected
        }
        return message
    }
    func chat(with person: UUID) async throws -> UUID {
        guard let id: UUID = try await call("open_chat", ["peer": person.key]) else { throw FloorProblem.unexpected }
        return id
    }
    func group(_ title: String, _ people: [UUID]) async throws -> UUID {
        guard let id: UUID = try await call("open_group", ["title": title, "people": people.map(\.key)]) else {
            throw FloorProblem.unexpected
        }
        return id
    }

    // MARK: Asking

    func mine() throws -> String {
        guard let session = sync.session else { throw FloorProblem.notAllowed }
        return session.user.key
    }

    /// Asks with this trader's sign-in, and gives whatever goes wrong its name.
    private func ask<Answer>(_ question: (Server, Server.Session) async throws -> Answer) async throws -> Answer {
        do {
            return try await sync.asking(question)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw FloorProblem(error)
        }
    }

    func call<T: Decodable>(_ function: String, _ arguments: [String: Any?] = [:]) async throws -> T? {
        let body = try JSONSerialization.data(withJSONObject: arguments.compactMapValues { $0 })
        let data = try await ask { server, session in
            try await server.ask("rest/v1/rpc/\(function)", body: body, session)
        }
        do { return try SyncedItems.decoder.decode(T?.self, from: data) } catch { throw FloorProblem.unexpected }
    }

    /// Where the picture can be seen from then on.
    func take(_ person: UUID, outOf chat: UUID) async throws {
        try await write("live_room_members?room_id=eq.\(chat.key)&user_id=eq.\(person.key)", method: "DELETE")
    }

    private func upload(_ picture: Data, to path: String) async throws -> String {
        try await ask { server, session in
            _ = try await server.ask("storage/v1/object/\(path)", body: picture, type: "image/jpeg", session)
            return server.address.appending(path: "storage/v1/object/public/\(path)").absoluteString
        }
    }

    func write(_ path: String, _ row: [String: Any]? = nil, method: String = "POST", prefer: String? = nil) async throws
    {
        let body = try row.map { try JSONSerialization.data(withJSONObject: $0) }
        // Nothing is asked back, because not everything that can be written can be read.
        let wishes = [prefer, "return=minimal"].compactMap { $0 }.joined(separator: ",")
        _ = try await ask { server, session in
            try await server.ask("rest/v1/\(path)", method: method, body: body, prefer: wishes, session)
        }
    }
}

private extension Date { var ms: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) } }

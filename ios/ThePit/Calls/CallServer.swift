import Foundation

/// A conversation that can be called, and who it's with.
struct Room: Equatable {
    var id: UUID
    /// A username, or a group's name.
    var name: String
    var isGroup = false
    /// The other person in a direct message.
    var other: String?
    /// Who is in the chat, by id, for saying who has joined a group's call.
    var names: [String: String] = [:]
    /// Where their photos are, by id.
    var photos: [String: String] = [:]
    var photo: String? { other.flatMap { photos[$0] } }
}

/// One way to get a call through, as WebRTC wants it.
struct Route: Equatable {
    var urls: [String]
    var username: String?
    var credential: String?

    /// Enough for most wifi and phone networks, and free. A strict network needs the relay the server adds.
    static let free = [Route(urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"])]
}

/// How calls show up among a chat's messages, the same on the website.
enum CallWords {
    static let started = "📞"
    static let notes = "📋 CALL NOTES\n" + String(repeating: "─", count: 26) + "\n"

    static func isCall(_ body: String) -> Bool { body.hasPrefix(started) }
    /// The notes themselves, when a message is notes from a call.
    static func notes(in body: String) -> String? { body.hasPrefix(notes) ? String(body.dropFirst(notes.count)) : nil }
    /// One line for the list of chats.
    static func short(_ body: String) -> String {
        isCall(body) ? "started a call" : notes(in: body).map { "Call notes: " + $0 } ?? body
    }
}

extension Server {
    /// Looks the room up instead of believing what an invitation says about it. Nil when I'm not in it.
    func room(_ id: UUID, _ session: Session) async throws -> Room? {
        struct Row: Decodable {
            struct Name: Decodable { var username: String, avatar_url: String? }
            var title: String, room_type: String, host_id: UUID, dm_peer_id: UUID?, host: Name?, peer: Name?
        }
        let query =
            "rest/v1/live_rooms?id=eq.\(id.key)&select=title,room_type,host_id,dm_peer_id,host:profiles!live_rooms_host_id_fkey(username,avatar_url),peer:profiles!live_rooms_dm_peer_id_fkey(username,avatar_url)"
        let data = try await ask(query, method: "GET", body: nil, session)
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else { throw Failure.broken(200) }
        guard let row = rows.first else { return nil }
        guard row.room_type == "dm" else { return Room(id: id, name: row.title, isGroup: true) }
        let mine = row.host_id == session.user
        guard mine || row.dm_peer_id == session.user else { return nil }
        let other = mine ? row.peer : row.host
        guard let person = (mine ? row.dm_peer_id : row.host_id)?.key else { return Room(id: id, name: "someone") }
        return Room(
            id: id,
            name: other?.username ?? "someone",
            other: person,
            photos: other?.avatar_url.map { [person: $0] } ?? [:]
        )
    }

    /// Calls are between people who follow each other. The server keeps to that too; this is for saying so.
    func mutual(_ other: String, _ session: Session) async throws -> Bool {
        struct Row: Decodable { var follower_id: UUID }
        let me = session.user.key
        let data = try await ask(
            "rest/v1/follows?or=(and(follower_id.eq.\(me),following_id.eq.\(other)),and(follower_id.eq.\(other),following_id.eq.\(me)))&select=follower_id",
            method: "GET",
            body: nil,
            session
        )
        return Set(((try? JSONDecoder().decode([Row].self, from: data)) ?? []).map(\.follower_id)).count == 2
    }

    /// The people I blocked, by id.
    func shutOut(_ session: Session) async throws -> Set<String> {
        struct Row: Decodable { var blocked_id: UUID }
        let data = try await ask(
            "rest/v1/blocks?blocker_id=eq.\(session.user.key)&select=blocked_id",
            method: "GET",
            body: nil,
            session
        )
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else { throw Failure.broken(200) }
        return Set(rows.map(\.blocked_id.key))
    }

    func myName(_ session: Session) async throws -> String {
        struct Row: Decodable { var username: String }
        let data = try await ask(
            "rest/v1/profiles?id=eq.\(session.user.key)&select=username",
            method: "GET",
            body: nil,
            session
        )
        return (try? JSONDecoder().decode([Row].self, from: data))?.first.map { "@" + $0.username } ?? "Someone"
    }

    /// The line in the chat that says a call started. It's also what rings a phone whose app is closed.
    func announce(_ room: Room, as name: String, _ session: Session) async throws {
        try await say("\(CallWords.started) \(name) started a call. Tap to join.", in: room, session)
    }

    /// What I wrote down during a call, in the same words the website uses.
    func send(notes: String, to room: Room, _ session: Session) async throws {
        try await say(CallWords.notes + notes, in: room, session)
    }

    private func say(_ body: String, in room: Room, _ session: Session) async throws {
        let row = ["room_id": room.id.key, "user_id": session.user.key, "body": body]
        _ = try await ask("rest/v1/live_room_messages", body: JSONEncoder().encode(row), session)
    }

    /// The notes a chat keeps together. The website keeps them in the same place.
    func sharedNotes(_ room: UUID, _ session: Session) async throws -> String {
        struct Row: Decodable { var notes: String }
        let data = try await ask("rest/v1/live_rooms?id=eq.\(room.key)&select=notes", method: "GET", body: nil, session)
        guard let row = (try? JSONDecoder().decode([Row].self, from: data))?.first else { throw Failure.broken(404) }
        return row.notes
    }

    /// Saves them, unless someone else did since I opened them. Then nothing is saved, and theirs comes back.
    func save(sharedNotes new: String, over old: String, in room: UUID, _ session: Session) async throws -> String? {
        let now = try await sharedNotes(room, session)
        guard now == old else { return now }
        _ = try await ask(
            "rest/v1/live_rooms?id=eq.\(room.key)",
            method: "PATCH",
            body: JSONEncoder().encode(["notes": new]),
            session
        )
        // The database leaves the row alone without a word when I'm not allowed.
        guard try await sharedNotes(room, session) == new else { throw Failure.refused }
        return nil
    }

    /// Rings someone who has the website or the app open.
    func ring(_ person: String, _ room: Room, as name: String, _ session: Session) async throws {
        let invite = [
            "kind": "call-invite", "from": session.user.key, "callerName": name, "title": name, "roomId": room.id.key,
            "sent_at": ISO8601DateFormatter().string(from: .now),
        ]
        let message: [String: Any] = [
            "topic": "user-calls-\(person)", "event": "call-invite", "payload": invite, "private": true,
        ]
        _ = try await ask(
            "realtime/v1/api/broadcast",
            body: JSONSerialization.data(withJSONObject: ["messages": [message]]),
            session
        )
    }

    /// Ways through strict networks, when the server has a relay. Calls work without one, just not everywhere.
    func routes(_ session: Session) async -> [Route] {
        struct Reply: Decodable {
            struct Ice: Decodable {
                var urls: [String]
                var username: String?
                var credential: String?
            }
            var iceServers: [Ice]
        }
        guard let data = try? await ask("functions/v1/call-routes", body: Data("{}".utf8), session),
            let reply = try? JSONDecoder().decode(Reply.self, from: data), !reply.iceServers.isEmpty
        else { return Route.free }
        return reply.iceServers.map { Route(urls: $0.urls, username: $0.username, credential: $0.credential) }
    }
}

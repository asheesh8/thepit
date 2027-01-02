import Foundation

/// Something another trader did that is about me.
struct Notice: Decodable, Identifiable, Equatable {
    enum Kind: String, Decodable { case follow, props, callout, comment, review }
    var id: String
    var kind: Kind
    /// Who did it, without the @.
    var who: String
    /// Where their photo is.
    var photo: String?
    /// The market of the trade it's about. Nil for a post.
    var symbol: String?
    /// What they wrote, if they wrote something.
    var words: String?
    var entry: UUID?
    var post: UUID?
    var at: Date

    /// The page it's about. Nil when someone followed me.
    var target: FloorItem.Ref? { entry.map { .init(kind: .trade, id: $0) } ?? post.map { .init(kind: .post, id: $0) } }

    /// What happened, as words after the name.
    var deed: String {
        let what = symbol.map { "my \($0) trade" } ?? "my post"
        switch kind {
        case .follow: return "started following me"
        case .props: return "gave \(what) props"
        case .callout: return "called out \(what)"
        case .comment: return "wrote on \(what)"
        case .review: return "opened a review of \(what)"
        }
    }
}

/// One line on the Notices page. Props for the same thing share a line, or a good trade would fill the page.
struct NoticeLine: Identifiable, Equatable {
    /// The newest of them.
    var notice: Notice
    /// How many more people did the same.
    var others = 0
    var id: String { notice.id }

    static func lines(_ notices: [Notice]) -> [NoticeLine] {
        var lines: [NoticeLine] = []
        var places: [UUID: Int] = [:]
        for notice in notices {
            guard notice.kind == .props, let what = notice.entry ?? notice.post else {
                lines.append(NoticeLine(notice: notice))
                continue
            }
            if let place = places[what] {
                lines[place].others += 1
            } else {
                places[what] = lines.count
                lines.append(NoticeLine(notice: notice))
            }
        }
        return lines
    }
}

/// A phone, as the server knows it.
struct Address: Equatable {
    enum Kind: String { case alert, call }
    var kind: Kind
    var token: String
}

/// What a phone that signed out still has to tell the server. Kept until it got through, so signing out without a
/// connection works too.
struct Goodbye: Codable, Equatable {
    var session: Server.Session
    var addresses: [String]

    /// Nil once it's said, or can't be said any more because the sign-in has ended by itself.
    func said(to server: Server) async -> Goodbye? {
        var left = self
        do {
            if session.until < Date.now.addingTimeInterval(60) { left.session = try await server.refresh(session) }
            while let token = left.addresses.last {
                do { try await server.forget(address: token, left.session) } catch Server.Failure.refused
                    where left.session == session
                {
                    left.session = try await server.refresh(session)
                    continue
                }
                left.addresses.removeLast()
            }
            await server.signOut(left.session)
            return nil
        } catch Server.Failure.unreachable { return left } catch { return nil }
    }
}

extension Server {
    func notices(_ session: Session) async throws -> [Notice] {
        let data = try await ask("rest/v1/rpc/my_notices", body: Data("{}".utf8), session)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let precise = ISO8601DateFormatter()
            precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            guard let date = precise.date(from: text) ?? ISO8601DateFormatter().date(from: text) else {
                throw Failure.broken(200)
            }
            return date
        }
        guard let notices = try? decoder.decode([Notice].self, from: data) else { throw Failure.broken(200) }
        return notices
    }

    func register(_ address: Address, _ session: Session) async throws {
        #if DEBUG
        let test = true
        #else
        let test = false
        #endif
        let body: [String: Any] = [
            "p_token": address.token, "p_kind": address.kind.rawValue, "p_platform": "ios",
            "p_app": Bundle.main.bundleIdentifier ?? "", "p_test": test,
        ]
        _ = try await ask("rest/v1/rpc/register_device", body: JSONSerialization.data(withJSONObject: body), session)
    }

    func forget(address token: String, _ session: Session) async throws {
        _ = try await ask("rest/v1/rpc/forget_device", body: JSONEncoder().encode(["p_token": token]), session)
    }

    func allow(calls: Bool, messages: Bool, groups: Bool, _ session: Session) async throws {
        _ = try await ask(
            "rest/v1/rpc/set_alerts",
            body: JSONEncoder().encode(["p_calls": calls, "p_messages": messages, "p_groups": groups]),
            session
        )
    }
}

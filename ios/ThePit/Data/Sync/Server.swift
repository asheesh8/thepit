import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The few things the app asks of ThePit’s server.
struct Server {
    struct Session: Codable, Equatable {
        var user: UUID
        var email: String
        var access: String
        var refresh: String
        var until: Date
    }

    enum Failure: Error, Equatable {
        /// No connection, or the server is having trouble. Trying later can work.
        case unreachable
        /// The sign-in has ended, or the password was wrong.
        case refused
        /// The server said no, and it won’t work by trying again. The status and the code say why.
        case turnedDown(status: Int, code: String = "")
        /// What was asked for isn’t there, or isn’t for this trader to see.
        case notThere
        /// The server answered with something this version can’t read.
        case unreadable
        /// What came back couldn’t be saved on the phone.
        case notSaved
        /// The server said why, in words for the trader.
        case said(String)
    }

    struct Change: Equatable {
        var key: SyncedItems.Key
        var base: Int?
        var body: String?
    }
    struct Reply: Decodable {
        var rev: Int
        var items: [SyncedItems.Row]
    }

    var address: URL
    /// The publishable key, the same one the website carries.
    var key: String
    var send: (URLRequest) async throws -> (Data, Int) = Server.overTheNetwork

    static func overTheNetwork(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    // MARK: Signing in

    func signIn(email: String, password: String) async throws -> Session {
        try await token("password", ["email": email, "password": password])
    }

    /// Names are looked up by the server, which never says whose email goes with one.
    func signIn(username: String, password: String) async throws -> Session {
        struct Tokens: Decodable { var access_token: String, refresh_token: String }
        let body = try JSONEncoder().encode(["username": username, "password": password])
        let data = try await ask("functions/v1/sign-in", body: body, nil)
        guard let tokens = try? JSONDecoder().decode(Tokens.self, from: data) else { throw Failure.unreadable }
        // The reply has no name or end time in it. Renewing once gives both.
        return try await token("refresh_token", ["refresh_token": tokens.refresh_token])
    }

    // MARK: New accounts

    func isTaken(username: String) async throws -> Bool {
        let data = try await ask("rest/v1/profiles?select=id&username=eq.\(username)", method: "GET", body: nil, nil)
        return data.count > 2
    }

    /// Nil when the trader has to open a link in their email first.
    func signUp(username: String, email: String, password: String) async throws -> Session? {
        struct New: Encodable { var email: String, password: String, data: [String: String] }
        let data = try await ask(
            "auth/v1/signup",
            body: JSONEncoder().encode(New(email: email, password: password, data: ["username": username])),
            nil
        )
        return Self.session(from: data)
    }

    /// Sends a link. The new password is chosen on the website, where the link opens.
    func forgot(email: String) async throws {
        _ = try await ask("auth/v1/recover", body: JSONEncoder().encode(["email": email]), nil)
    }

    func deleteAccount(_ session: Session) async throws {
        _ = try await ask("functions/v1/delete-account", body: Data("{}".utf8), session)
    }

    func refresh(_ session: Session) async throws -> Session {
        try await token("refresh_token", ["refresh_token": session.refresh])
    }

    func signOut(_ session: Session) async {
        _ = try? await ask("auth/v1/logout?scope=local", body: Data("{}".utf8), session)
    }

    private static func session(from data: Data) -> Session? {
        struct Token: Decodable {
            struct User: Decodable {
                var id: UUID
                var email: String?
            }
            var access_token: String, refresh_token: String, expires_in: Double, user: User
        }
        guard let token = try? JSONDecoder().decode(Token.self, from: data) else { return nil }
        return Session(
            user: token.user.id,
            email: token.user.email ?? "",
            access: token.access_token,
            refresh: token.refresh_token,
            until: Date.now.addingTimeInterval(token.expires_in)
        )
    }

    private func token(_ grant: String, _ body: [String: String]) async throws -> Session {
        let data = try await ask("auth/v1/token?grant_type=\(grant)", body: JSONEncoder().encode(body), nil)
        guard let session = Self.session(from: data) else { throw Failure.unreadable }
        return session
    }

    // MARK: The journal

    func sync(since: Int, changes: [Change], kinds: [SyncedItems.Kind], _ session: Session) async throws -> Reply {
        let rows = changes.map {
            "{\"kind\":\"\($0.key.kind.rawValue)\",\"key\":\"\($0.key.key)\",\"base\":\($0.base.map(String.init) ?? "null"),\"body\":\($0.body ?? "null")}"
        }
        let body =
            "{\"since\":\(since),\"changes\":[\(rows.joined(separator: ","))],\"kinds\":[\(kinds.map { "\"\($0.rawValue)\"" }.joined(separator: ","))]}"
        let data = try await ask("rest/v1/rpc/sync_journal", body: Data(body.utf8), session)
        guard let reply = try? SyncedItems.decoder.decode(Reply.self, from: data) else { throw Failure.unreadable }
        return reply
    }

    /// Empties the trader’s journal in their account.
    func erase(_ session: Session) async throws {
        _ = try await ask("rest/v1/rpc/erase_journal", body: Data("{}".utf8), session)
    }

    /// Takes one kind of thing out of the account, and leaves it on every phone.
    func forget(_ kind: SyncedItems.Kind, _ session: Session) async throws {
        _ = try await ask("rest/v1/journal_items?kind=eq.\(kind.rawValue)", method: "DELETE", body: nil, session)
    }

    func ask(
        _ path: String,
        method: String = "POST",
        body: Data?,
        type: String = "application/json",
        prefer: String? = nil,
        _ session: Session?
    ) async throws -> Data {
        var request = URLRequest(
            url: URL(string: path, relativeTo: address.appending(path: "/"))!.absoluteURL,
            timeoutInterval: 30
        )
        request.httpMethod = method
        request.httpBody = body
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let session { request.setValue("Bearer \(session.access)", forHTTPHeaderField: "Authorization") }
        let data: Data
        let status: Int
        do { (data, status) = try await send(request) } catch { throw Failure.unreachable }
        struct Problem: Decodable {
            var error_code: String?
            var error: String?
        }
        let problem = (200..<300).contains(status) ? nil : try? JSONDecoder().decode(Problem.self, from: data)
        switch status {
        case 200..<300: return data
        case 400..<500 where path.hasPrefix("functions/v1/sign-in") && problem?.error != nil:
            throw Failure.said(problem!.error!)
        case 400 where problem?.error_code == "email_not_confirmed":
            throw Failure.turnedDown(status: 400, code: "email_not_confirmed")
        // Supabase answers a wrong password and an ended sign-in with 400.
        case 400 where path.hasPrefix("auth/v1/token"), 401, 403: throw Failure.refused
        case 429 where problem?.error_code != nil: throw Failure.turnedDown(status: 429, code: problem!.error_code!)
        // The website's limits on how fast anyone can post.
        case 400 where String(decoding: data, as: UTF8.self).contains("too fast"): throw Failure.turnedDown(status: 429)
        case 408, 429, 500...: throw Failure.unreachable
        default: throw Failure.turnedDown(status: status, code: problem?.error_code ?? "")
        }
    }
}

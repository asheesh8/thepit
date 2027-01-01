import Foundation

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
        /// The server answered, and it won’t work by trying again.
        case broken(Int)
    }

    struct Change: Equatable { var key: Journal.Key; var base: Int?; var body: String? }
    struct Reply: Decodable { var rev: Int; var items: [Journal.Row] }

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

    func refresh(_ session: Session) async throws -> Session {
        try await token("refresh_token", ["refresh_token": session.refresh])
    }

    func signOut(_ session: Session) async {
        _ = try? await ask("auth/v1/logout?scope=local", body: Data("{}".utf8), session)
    }

    private func token(_ grant: String, _ body: [String: String]) async throws -> Session {
        struct Token: Decodable {
            struct User: Decodable { var id: UUID; var email: String? }
            var access_token: String, refresh_token: String, expires_in: Double, user: User
        }
        let data = try await ask("auth/v1/token?grant_type=\(grant)", body: JSONEncoder().encode(body), nil)
        guard let token = try? JSONDecoder().decode(Token.self, from: data) else { throw Failure.broken(200) }
        return Session(user: token.user.id, email: token.user.email ?? "", access: token.access_token, refresh: token.refresh_token,
                       until: Date.now.addingTimeInterval(token.expires_in))
    }

    // MARK: The journal

    func sync(since: Int, changes: [Change], kinds: [Journal.Kind], _ session: Session) async throws -> Reply {
        let rows = changes.map { "{\"kind\":\"\($0.key.kind.rawValue)\",\"key\":\"\($0.key.key)\",\"base\":\($0.base.map(String.init) ?? "null"),\"body\":\($0.body ?? "null")}" }
        let body = "{\"since\":\(since),\"changes\":[\(rows.joined(separator: ","))],\"kinds\":[\(kinds.map { "\"\($0.rawValue)\"" }.joined(separator: ","))]}"
        let data = try await ask("rest/v1/rpc/sync_journal", body: Data(body.utf8), session)
        guard let reply = try? Journal.decoder.decode(Reply.self, from: data) else { throw Failure.broken(200) }
        return reply
    }

    /// Empties the trader’s journal in their account.
    func erase(_ session: Session) async throws {
        _ = try await ask("rest/v1/rpc/erase_journal", body: Data("{}".utf8), session)
    }

    /// Takes one kind of thing out of the account, and leaves it on every phone.
    func forget(_ kind: Journal.Kind, _ session: Session) async throws {
        _ = try await ask("rest/v1/journal_items?kind=eq.\(kind.rawValue)", method: "DELETE", body: nil, session)
    }

    func ask(_ path: String, method: String = "POST", body: Data?, type: String = "application/json", prefer: String? = nil, _ session: Session?) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: address.appending(path: "/"))!.absoluteURL, timeoutInterval: 30)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let session { request.setValue("Bearer \(session.access)", forHTTPHeaderField: "Authorization") }
        let data: Data, status: Int
        do { (data, status) = try await send(request) } catch { throw Failure.unreachable }
        switch status {
        case 200..<300: return data
        // Supabase answers a wrong password and an ended sign-in with 400.
        case 400 where session == nil, 401, 403: throw Failure.refused
        // The website's limits on how fast anyone can post.
        case 400 where String(decoding: data, as: UTF8.self).contains("too fast"): throw Failure.broken(429)
        case 408, 429, 500...: throw Failure.unreachable
        default: throw Failure.broken(status)
        }
    }
}

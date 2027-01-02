import Foundation
import Observation

/// Holds the sign-in, renews it, and asks the server with it. It knows nothing about the journal.
@MainActor @Observable
final class AccountAccess {
    private(set) var session: Server.Session?
    @ObservationIgnored let server: Server?
    /// The server won't take this sign-in any more, so the trader has to sign in again.
    @ObservationIgnored var onRefused: () -> Void = {}
    /// Goes up whenever the account changes hands, so an answer that was on its way is thrown out.
    @ObservationIgnored private(set) var accountSession = 0
    @ObservationIgnored private let secrets: Secrets
    @ObservationIgnored private var renewal: Task<Server.Session, Error>?

    init(server: Server?, secrets: Secrets) {
        self.server = server
        self.secrets = secrets
    }

    /// Picks up the sign-in from the last time the app was open.
    func restore() {
        session = secrets.read()
    }

    /// False when the iPhone couldn't keep the sign-in. Then nothing has changed.
    func begin(_ new: Server.Session) -> Bool {
        guard secrets.write(new) else { return false }
        accountSession += 1
        session = new
        return true
    }

    func end() {
        accountSession += 1
        renewal = nil
        session = nil
        secrets.write(nil)
    }

    /// Asks with a sign-in that is still good, and renews it once if the server says it isn’t.
    func asking<T>(_ ask: (Server, Server.Session) async throws -> T) async throws -> T {
        guard let server, var session else { throw Server.Failure.refused }
        if session.until < Date.now.addingTimeInterval(60) { session = try await renew() }
        do { return try await ask(server, session) } catch Server.Failure.refused {
            return try await ask(server, renew())
        }
    }

    /// A sign-in can be renewed only once, so two askers share one renewal.
    private func renew() async throws -> Server.Session {
        if let renewal { return try await renewal.value }
        guard let server, let session else { throw Server.Failure.refused }
        let accountSession = accountSession
        let task = Task { try await server.refresh(session) }
        renewal = task
        defer { renewal = nil }
        do {
            let new = try await task.value
            guard accountSession == self.accountSession else { throw CancellationError() }
            self.session = new
            secrets.write(new)
            return new
        } catch Server.Failure.refused {
            if accountSession == self.accountSession { onRefused() }
            throw Server.Failure.refused
        }
    }
}

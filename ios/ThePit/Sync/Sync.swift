import Foundation
import Observation

/// The signed-in trader, and a way to ask the server for their things. Renews the sign-in by itself.
struct Trader {
    let id: UUID
    fileprivate let send: (String, String, Data?, String?) async throws -> Data

    /// `path` is relative to the server, such as "rest/v1/strategies?select=id".
    func ask(_ path: String, method: String = "GET", json: Data? = nil, prefer: String? = nil) async throws -> Data {
        try await send(path, method, json, prefer)
    }
}

/// Something else that travels with the journal.
@MainActor protocol Companion: AnyObject {
    /// At the start of every sync, before the journal goes. The journal goes even if this throws.
    func sync(_ trader: Trader) async throws
    /// "Delete everything" while signed in. Throwing stops it, and then nothing on the phone is deleted.
    func erase(_ trader: Trader) async throws
    /// True: everything on the phone is deleted. False: only the account is gone, so the phone keeps its own.
    func forget(phoneToo: Bool)
}

/// Keeps a copy of the journal in the trader’s ThePit account. The phone always works without it: everything is
/// written here first, and sent when there is a connection.
@MainActor @Observable
final class Sync {
    /// What this phone and the account last agreed on.
    struct Known: Codable, Equatable {
        struct Seen: Codable, Equatable {
            var rev: Int
            var body: String?
        }
        var user: UUID
        var email: String
        var rev = 0
        var items: [SyncedItems.Key: Seen] = [:]
        /// Sleep, mood and arguments are only sent when the trader says so.
        var checkIns = false
        var at: Date?
        /// A newer app may read what an older one couldn’t, so it asks for everything once more.
        var build = Sync.build
    }

    enum Trouble: Equatable { case offline, signedOut, broken }
    enum SignInProblem: Equatable {
        case wrong, offline
        case someoneElse(String)
        case broken
        case unconfirmed, taken, emailTaken, easyPassword, badEmail, tooMany
        /// Words from the server itself.
        case said(String)
    }
    enum SignUp: Equatable {
        case signedIn, checkEmail
        case failed(SignInProblem)
    }

    nonisolated static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }
    nonisolated static var home: URL { URL.applicationSupportDirectory.appending(path: "account.json") }

    private(set) var known: Known?
    private(set) var session: Server.Session?
    private(set) var busy = false
    private(set) var trouble: Trouble?
    /// The sign-in is there but can't be opened. Nothing is sent or cleared then.
    var isLocked: Bool { file.isLocked }

    let website: Website
    @ObservationIgnored var companions: [Companion] = []
    @ObservationIgnored let server: Server?
    /// Ends the old sign-in. Notices takes this over, so the phone is forgotten with it.
    @ObservationIgnored var onLeaving: (Server, Server.Session) async -> Void = { await $0.signOut($1) }
    @ObservationIgnored private let file: SavedFile
    @ObservationIgnored private let secrets: Secrets
    @ObservationIgnored private let store: CheckInStore
    @ObservationIgnored private let ledger: Ledger
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var refreshing: Task<Server.Session, Error>?
    /// Goes up whenever the account changes hands, so an answer that was on its way is thrown out.
    @ObservationIgnored private var accountSession = 0

    init(server: Server?, file: URL = Sync.home, secrets: Secrets, store: CheckInStore, ledger: Ledger) {
        self.server = server
        self.file = SavedFile(file)
        self.secrets = secrets
        self.store = store
        self.ledger = ledger
        website = Website(file: file.deletingLastPathComponent().appending(path: "website.json"))
        guard server != nil else { return }
        let data = self.file.read()
        // Signing out now would lose a sign-in that is only hidden.
        guard !isLocked else { return }
        // One this version can't read means signing in again. The journal itself is not in it.
        known = data.flatMap { try? JSONDecoder().decode(Known.self, from: $0) }
        // iPhones keep passwords after an app is deleted. A fresh install starts signed out.
        if known == nil { secrets.write(nil) } else { session = secrets.read() }
        if session == nil, known != nil { trouble = .signedOut }
        // A book that couldn’t be read is not a book the trader emptied. Fetch it again, delete nothing.
        if ledger.hasNoReadableBook {
            known?.items = [:]
            known?.rev = 0
        }
        if known?.checkIns == true, store.signed.isEmpty {
            known!.items = known!.items.filter { $0.key.kind != .checkin }
            known!.rev = 0
        }
        if known?.build != Sync.build {
            known?.rev = 0
            known?.build = Sync.build
        }
    }

    var isOn: Bool { session != nil && known != nil }

    // MARK: Signing in and out

    /// With an email or a username.
    func signIn(_ name: String, password: String) async -> SignInProblem? {
        guard let server, !isLocked else { return .broken }
        await waitUntilIdle()
        busy = true
        defer { busy = false }
        do {
            let new =
                try await name.contains("@")
                ? server.signIn(email: name, password: password) : server.signIn(username: name, password: password)
            return await begin(new)
        } catch { return Self.problem(error) }
    }

    /// The website's own rule: letters, numbers and _, 3 to 15 of them.
    nonisolated static func username(_ typed: String) -> String {
        String(typed.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "_" }.prefix(15))
    }

    func isTaken(_ username: String) async -> SignInProblem? {
        do { return try await server?.isTaken(username: username) == true ? .taken : nil } catch {
            return Self.problem(error)
        }
    }

    func signUp(username: String, email: String, password: String) async -> SignUp {
        guard let server, !isLocked else { return .failed(.broken) }
        // Asked first, so no account is made that this phone then couldn't use.
        if let known { return .failed(.someoneElse(known.email)) }
        await waitUntilIdle()
        busy = true
        defer { busy = false }
        do {
            guard let new = try await server.signUp(username: username, email: email, password: password) else {
                return .checkEmail
            }
            return await begin(new).map { .failed($0) } ?? .signedIn
        } catch { return .failed(Self.problem(error)) }
    }

    /// Says the same whether or not anyone has that email.
    func forgot(email: String) async -> SignInProblem? {
        do {
            try await server?.forgot(email: email)
            return nil
        } catch { return Self.problem(error) }
    }

    private func begin(_ new: Server.Session) async -> SignInProblem? {
        if let known, known.user != new.user {
            await server?.signOut(new)
            return .someoneElse(known.email)
        }
        guard secrets.write(new) else {
            await server?.signOut(new)
            return .broken
        }
        accountSession += 1
        session = new
        var next = known ?? Known(user: new.user, email: new.email)
        next.email = new.email
        keep(next)
        trouble = nil
        soon(after: 0)
        return nil
    }

    private static func problem(_ error: Error) -> SignInProblem {
        switch error {
        case Server.Failure.refused: .wrong
        case Server.Failure.unreachable: .offline
        case Server.Failure.said(let words): .said(words)
        case Server.Failure.broken(_, let code):
            switch code {
            case "email_not_confirmed": .unconfirmed
            case "weak_password": .easyPassword
            case "user_already_exists", "email_exists": .emailTaken
            case "email_address_invalid", "validation_failed": .badEmail
            case "over_email_send_rate_limit", "over_request_rate_limit": .tooMany
            default: .broken
            }
        default: .broken
        }
    }

    /// The journal stays on this iPhone, and the copy stays in the account.
    func signOut() async {
        let old = session
        drop()
        if let server, let old { await onLeaving(server, old) }
    }

    private func drop() {
        accountSession += 1
        waiting?.cancel()
        refreshing = nil
        session = nil
        secrets.write(nil)
        trouble = known == nil ? nil : .signedOut
    }

    /// Empties the account’s copy, then signs out. False when the server couldn’t be reached, and then nothing has
    /// changed.
    func erase() async -> Bool {
        if session != nil {
            // Something on its way must not land after the account was emptied.
            waiting?.cancel()
            await waitUntilIdle()
            busy = true
            defer { busy = false }
            do {
                for companion in companions { try await companion.erase(trader) }
                try await asking { server, session in try await server.erase(session) }
            } catch { return false }
            await signOut()
        }
        for companion in companions { companion.forget(phoneToo: true) }
        forgetOwner()
        return true
    }

    /// Deletes the account itself, and everything in it on the website. What is on this iPhone stays.
    func deleteAccount() async -> Bool {
        waiting?.cancel()
        await waitUntilIdle()
        guard session != nil else { return false }
        busy = true
        defer { busy = false }
        do { try await asking { server, session in try await server.deleteAccount(session) } } catch { return false }
        for companion in companions { companion.forget(phoneToo: false) }
        drop()
        forgetOwner()
        return true
    }

    private func forgetOwner() {
        known = nil
        trouble = nil
        website.forget()
        file.erase()
    }

    /// Turning check-ins off also takes them out of the account. False when that didn’t happen.
    func send(checkIns on: Bool) async -> Bool {
        await waitUntilIdle()
        guard var next = known, next.checkIns != on else { return false }
        if !on {
            busy = true
            defer { busy = false }
            do { try await asking { server, session in try await server.forget(.checkin, session) } } catch {
                return false
            }
            guard known != nil else { return false }
            next = known!
        }
        next.checkIns = on
        next.items = next.items.filter { $0.key.kind != .checkin }
        if on { next.rev = 0 }
        keep(next)
        soon(after: 0)
        return true
    }

    // MARK: Keeping up

    /// Something was written. Waits a moment, so a few quick changes go together.
    func soon(after seconds: Double = 2) {
        guard isOn else { return }
        waiting?.cancel()
        waiting = Task {
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled else { return }
            await now()
        }
    }

    /// Sends what changed here and takes what changed elsewhere, until both sides agree.
    /// `everything` also brings the website's side down again, however recently that was done.
    func now(everything: Bool = false) async {
        // A change made while one is running is picked up by the next round of it.
        guard isOn, !busy else { return }
        // What a locked file holds is missing here, and must not look deleted.
        guard !ledger.isLocked, !store.isLocked else { return }
        busy = true
        defer { busy = false }
        do {
            var late: Error?
            for companion in companions {
                do { try await companion.sync(trader) } catch Server.Failure.refused {
                    throw Server.Failure.refused
                } catch { late = error }
            }
            try await syncUntilSettled()
            // After the journal, so an account that is in both keeps what the phone knows about it.
            let accounts = known?.items.keys.filter { $0.kind == .account }.map(\.key) ?? []
            try await website.fetch(trader, into: ledger, known: Set(accounts), now: everything)
            if !changes().isEmpty { try await syncUntilSettled() }
            if let late { throw late }
            trouble = nil
        } catch Server.Failure.refused {
            trouble = .signedOut
        } catch Server.Failure.unreachable {
            trouble = .offline
        } catch is CancellationError {
        } catch { trouble = .broken }
    }

    private func waitUntilIdle() async { while busy { try? await Task.sleep(for: .milliseconds(50)) } }

    private func syncUntilSettled() async throws {
        for _ in 0..<50 {
            try await exchange(Array(changes().prefix(500)))
            if changes().isEmpty { break }
        }
    }

    /// Only worth asking while `isOn`.
    var trader: Trader {
        Trader(id: known?.user ?? UUID()) { [weak self] path, method, json, prefer in
            guard let self else { throw CancellationError() }
            return try await self.asking { server, session in
                try await server.ask(path, method: method, body: json, prefer: prefer, session)
            }
        }
    }

    private var kinds: [SyncedItems.Kind] {
        SyncedItems.Kind.allCases.filter { $0 != .checkin || known?.checkIns == true }
    }
    private var syncedItems: SyncedItems {
        SyncedItems(checkIns: known?.checkIns == true ? store.signed : nil, book: ledger.book)
    }

    private func changes() -> [Server.Change] {
        guard let known else { return [] }
        let here = syncedItems.items
        return Set(here.keys).union(known.items.keys)
            // No screen deletes a single check-in, so a missing one was lost, not deleted.
            .filter { here[$0] != known.items[$0]?.body && !($0.kind == .checkin && here[$0] == nil) }
            .map { Server.Change(key: $0, base: known.items[$0]?.rev, body: here[$0]) }
            // Accounts go first, because the website names a trade after its account.
            .sorted {
                (SyncedItems.Kind.allCases.firstIndex(of: $0.key.kind)!, $0.key.key) < (
                    SyncedItems.Kind.allCases.firstIndex(of: $1.key.kind)!, $1.key.key
                )
            }
    }

    private func exchange(_ changes: [Server.Change]) async throws {
        guard let before = known else { return }
        let accountSession = accountSession
        let kinds = kinds
        let reply = try await asking { server, session in
            try await server.sync(since: before.rev, changes: changes, kinds: kinds, session)
        }
        guard accountSession == self.accountSession, var next = known else { throw CancellationError() }

        let sent = Dictionary(uniqueKeysWithValues: changes.map { ($0.key, $0.body) })
        let here = syncedItems.items
        let day = TradingDay()
        var taken: [SyncedItems.Key: String?] = [:]
        for row in reply.items {
            let mine = here[row.key]
            let agreed = next.items[row.key]?.body
            next.items[row.key] = .init(rev: row.rev, body: row.body)
            if row.unreadable || mine == row.body { continue }
            if let sent = sent[row.key], sent == row.body { continue }
            let result =
                mine == agreed ? row.body : SyncedItems.settle(row.key.kind, here: mine, there: row.body, day: day)
            if result != mine { taken[row.key] = .some(result) }
        }
        if !taken.isEmpty {
            makeRoom(for: taken)
            ledger.apply(taken)
            store.apply(taken)
            // Not written down yet, so it is not agreed yet either.
            if ledger.saveFailed || store.saveFailed { throw Server.Failure.broken(0) }
        }
        next.rev = max(next.rev, reply.rev)
        next.at = Clock.now
        keep(next)
    }

    /// Accounts go by their names. One made here with the same name as one that is arriving becomes "#2".
    private func makeRoom(for taken: [SyncedItems.Key: String?]) {
        for case (let key, let text?) in taken
        where key.kind == .account && !ledger.book.accounts.contains(where: { $0.id.key == key.key }) {
            guard let new: PropAccount = SyncedItems.read(text), let old = ledger.account(named: new.name) else {
                continue
            }
            let freeName = ledger.freeName(like: new.name)
            ledger.renameAccount(old.id, to: freeName)
            store.rename(account: old.name, to: freeName)
        }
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
        if let refreshing { return try await refreshing.value }
        guard let server, let session else { throw Server.Failure.refused }
        let accountSession = accountSession
        let task = Task { try await server.refresh(session) }
        refreshing = task
        defer { refreshing = nil }
        do {
            let new = try await task.value
            guard accountSession == self.accountSession else { throw CancellationError() }
            self.session = new
            secrets.write(new)
            return new
        } catch Server.Failure.refused {
            if accountSession == self.accountSession { drop() }
            throw Server.Failure.refused
        }
    }

    private func keep(_ next: Known) {
        guard !isLocked else { return }
        known = next
        // If this can’t be written, the next launch asks again from the last place. Nothing is lost.
        try? file.write(JSONEncoder().encode(next))
    }
}

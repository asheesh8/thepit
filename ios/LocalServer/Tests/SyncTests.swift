import Foundation
import Testing

@testable import ThePit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The local server’s visitor key, signed with the throwaway secret in docker-compose.yml.
let localKey =
    "eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJyb2xlIjogImFub24iLCAiZXhwIjogNDEwMjQ0NDgwMH0.JgXXlQ2BVkisRuD2O7la1Z6iTKa-Z-jw1IZGhteBxbw"

/// Real sign-ins and a real database, on this machine only. Every test makes its own traders.
@MainActor final class Phone {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let defaults: UserDefaults
    private let port: Int
    var store: CheckInStore, ledger: Ledger, sync: Sync
    var wire = Wire()
    final class Wire {
        var down = false
        var kept: Server.Session?
        var calls = 0
        var paths: [String] = []
        var before: (() async -> Void)?
        var after: (() async -> Void)?
    }

    init(port: Int = 54321) {
        self.port = port
        defaults = UserDefaults(suiteName: folder.lastPathComponent)!
        (store, ledger, sync) = Self.open(folder, defaults, wire, port)
    }

    private static func open(_ folder: URL, _ defaults: UserDefaults, _ wire: Wire, _ port: Int) -> (
        CheckInStore, Ledger, Sync
    ) {
        let server = Server(address: URL(string: "http://localhost:\(port)")!, key: localKey) { request in
            if wire.down { throw URLError(.notConnectedToInternet) }
            wire.calls += 1
            if request.url!.path.contains("sync_journal"), let before = wire.before {
                wire.before = nil
                await before()
            }
            let answer = try await Server.overTheNetwork(request)
            wire.paths.append(request.url!.path)
            if request.url!.path.contains("sync_journal"), let after = wire.after {
                wire.after = nil
                await after()
            }
            return answer
        }
        let store = CheckInStore(file: folder.appending(path: "check-ins.json"), defaults: defaults)
        let ledger = Ledger(file: folder.appending(path: "ledger.json"))
        let secrets = Secrets(
            read: { wire.kept },
            save: {
                wire.kept = $0
                return true
            }
        )
        return (
            store, ledger,
            Sync(
                server: server,
                file: folder.appending(path: "account.json"),
                secrets: secrets,
                store: store,
                ledger: ledger
            )
        )
    }

    /// The app was closed and opened again.
    func reopen() { (store, ledger, sync) = Self.open(folder, defaults, wire, port) }

    func settle() async { await sync.now() }

    func signIn(_ trader: Person) async {
        #expect(await sync.signIn(trader.email, password: "correct horse") == nil)
        await finish()
    }
    /// The first copy starts by itself after signing in.
    func finish() async {
        try? await Task.sleep(for: .milliseconds(50))
        while sync.busy { try? await Task.sleep(for: .milliseconds(20)) }
        await sync.now()
    }
}

struct Person {
    var email: String, id: UUID, access: String

    static func make(_ username: String? = nil) async throws -> Person {
        let email = "\(UUID().uuidString.lowercased())@example.com"
        let data = try await call(
            "auth/v1/signup",
            ["email": email, "password": "correct horse", "data": username.map { ["username": $0] } ?? [:]]
                as [String: Any],
            nil
        )
        struct Made: Decodable {
            struct User: Decodable { var id: UUID }
            var access_token: String
            var user: User
        }
        let made = try JSONDecoder().decode(Made.self, from: data)
        return Person(email: email, id: made.user.id, access: made.access_token)
    }

    static func call(_ path: String, _ body: Any?, _ access: String?, method: String = "POST") async throws -> Data {
        var request = URLRequest(url: URL(string: "http://localhost:54321/\(path)")!)
        request.httpMethod = method
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=representation", forHTTPHeaderField: "Prefer")
        if let access { request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization") }
        return try await URLSession.shared.data(for: request).0
    }

    /// What the website would read, signed in as this trader, or as a visitor.
    func rows(_ query: String, visitor: Bool = false) async throws -> [[String: Any]] {
        try JSONSerialization.jsonObject(
            with: await Self.call("rest/v1/\(query)", nil, visitor ? nil : access, method: "GET")
        ) as? [[String: Any]] ?? []
    }
}

@MainActor @Suite(.serialized) struct SyncTests {
    let day = TradingDay()

    private func account(_ name: String = "Topstep 50K Combine", balance: Int = 50_200) -> PropAccount {
        PropAccount(
            name: name,
            start: 50_000,
            maxLoss: 2_000,
            rule: .highestClose,
            lock: 50_000,
            balance: balance,
            highest: 51_500
        )
    }

    private func trade(_ result: Int, _ account: PropAccount? = nil, at: Date = .now) -> Trade {
        Trade(
            at: at,
            result: result,
            side: .short,
            market: "MNQ",
            account: account?.id,
            inPlan: false,
            tag: .gettingBack,
            note: "too early"
        )
    }

    private func checkIn(_ loss: Int = 300, at: Date = .now) -> CheckIn {
        var c = CheckIn(day: day)
        c.sleep = .sevenPlus
        c.mood = .calm
        c.push = .nothing
        c.argument = .no
        c.body = .high
        c.keptGoingAfterBody = true
        c.account = Account(name: "Topstep 50K Combine", room: 700)
        c.stop = .init(loss: loss, trades: 3)
        c.setup = .openingRange
        c.promise = .walkAway
        c.signedAt = at
        return c
    }

    private func full(_ phone: Phone) -> PropAccount {
        let a = account()
        phone.ledger.change { $0.accounts = [a] }
        phone.ledger.add(trade(-100, a), promise: .walkAway)
        phone.ledger.add(Money(kind: .fee, amount: 95, account: a.name))
        phone.ledger.close(Closing(day: day.previous, traded: false, note: "wait", signedAt: .now))
        phone.ledger.change { $0.weeks = [WeekNote(week: day.week[0], change: "two trades")] }
        phone.store.sign(checkIn())
        return a
    }

    /// The same words either way, whatever order the lists are in.
    private func same(_ a: Phone, _ b: Phone, checkIns: Bool = false) -> Bool {
        SyncedItems(checkIns: checkIns ? a.store.signed : nil, book: a.ledger.book)
            == SyncedItems(checkIns: checkIns ? b.store.signed : nil, book: b.ledger.book)
    }

    @Test func aNewPhoneGetsTheWholeJournalBack() async throws {
        let trader = try await Person.make()
        let old = Phone()
        let new = Phone()
        _ = full(old)
        await old.signIn(trader)
        await new.signIn(trader)
        #expect(old.sync.trouble == nil && new.sync.trouble == nil)
        #expect(new.ledger.book.trades.count == 1 && same(old, new))
        #expect(new.ledger.book.accounts.first?.room(on: day) == 600)
        // Check-ins stay home until the trader says otherwise.
        #expect(new.store.signed.isEmpty)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").isEmpty)
        // Nothing left to say.
        let calls = old.wire.calls
        await old.settle()
        #expect(old.wire.calls == calls + 1, "\(old.wire.paths)")
        new.reopen()
        await new.settle()
        #expect(same(old, new))
    }

    @Test func tradesShowOnTheWebsiteAndStayPrivate() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        let a = full(phone)
        await phone.signIn(trader)
        let rows = try await trader.rows("entries?select=*&user_id=eq.\(trader.id)")
        #expect(rows.count == 1)
        let row = rows[0]
        #expect(
            row["symbol"] as? String == "MNQ" && row["direction"] as? String == "short" && row["pnl"] as? Int == -100
        )
        #expect(
            row["tags"] as? [String] == ["unplanned", "revenge"] && row["trade_context"] as? String == "combine"
                && row["reflection"] as? String == "too early"
        )
        #expect(row["is_public"] as? Bool == false)
        #expect(try await trader.rows("entries?select=id&id=eq.\(row["id"]!)", visitor: true).isEmpty)
        // Removed on the phone, gone from the website.
        phone.ledger.remove(phone.ledger.book.trades[0])
        await phone.settle()
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").isEmpty)
        // Shared on the website, kept there.
        phone.ledger.add(trade(50, a), promise: nil)
        await phone.settle()
        _ = try await Person.call(
            "rest/v1/entries?user_id=eq.\(trader.id)",
            ["is_public": true, "reflection": "mine"],
            trader.access,
            method: "PATCH"
        )
        phone.ledger.remove(phone.ledger.book.trades[0])
        await phone.settle()
        #expect(
            try await trader.rows("entries?select=reflection&user_id=eq.\(trader.id)", visitor: true).first?[
                "reflection"
            ] as? String == "mine"
        )
    }

    @Test func nobodyElseCanReadOrWriteIt() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let phone = Phone()
        _ = full(phone)
        await phone.signIn(trader)
        #expect(await phone.sync.send(checkIns: true))
        await phone.finish()
        #expect(try await trader.rows("journal_items?select=key").count > 5)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").count == 1)
        #expect(try await other.rows("journal_items?select=key").isEmpty)
        #expect(try await trader.rows("journal_items?select=key", visitor: true).isEmpty)
        let forged = try await Person.call(
            "rest/v1/journal_items",
            ["user_id": trader.id.uuidString, "kind": "week", "key": "x", "rev": 1, "body": [:]],
            other.access
        )
        #expect(String(decoding: forged, as: UTF8.self).contains("42501"))
        let visitor = try await Person.call(
            "rest/v1/rpc/sync_journal",
            ["since": 0, "changes": [], "kinds": ["trade"]],
            nil
        )
        #expect(String(decoding: visitor, as: UTF8.self).contains("42501"))
    }

    /// Someone who knows a shared trade's id can't change or take over that trade.
    @Test func someoneElsesSharedTradeIsSafe() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let id = UUID().uuidString.lowercased()
        _ = try await Person.call(
            "rest/v1/entries",
            ["id": id, "user_id": trader.id.uuidString, "symbol": "NQ", "pnl": 10, "is_public": true],
            trader.access
        )
        for body in [["market": "ES", "side": "long", "result": -1, "at": 0, "inPlan": true] as Any, NSNull()] {
            _ = try await Person.call(
                "rest/v1/rpc/sync_journal",
                [
                    "since": 0, "changes": [["kind": "trade", "key": id, "base": NSNull(), "body": body]],
                    "kinds": ["trade"],
                ],
                other.access
            )
        }
        #expect(
            try await trader.rows("entries?select=symbol,pnl&user_id=eq.\(trader.id)").first?["symbol"] as? String
                == "NQ"
        )
    }

    @Test func workWithoutAConnectionIsSentLater() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        let other = Phone()
        let a = full(phone)
        await phone.signIn(trader)
        phone.wire.down = true
        phone.ledger.add(trade(-50, a), promise: .walkAway)
        await phone.settle()
        #expect(phone.sync.trouble == .offline && phone.sync.isOn)
        phone.reopen()
        phone.wire.down = false
        await phone.settle()
        #expect(phone.sync.trouble == nil)
        await other.signIn(trader)
        #expect(
            other.ledger.trades(on: day).count == 2 && other.ledger.lossesInARow(on: day) == 2
                && other.ledger.book.hold != nil
        )
    }

    /// The answer never arrived, so the phone sends the same thing twice.
    @Test func aLostAnswerDoesNotDoubleATrade() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        let a = full(phone)
        await phone.signIn(trader)
        phone.ledger.add(trade(-50, a), promise: nil)
        let wire = phone.wire
        wire.after = {}
        let before = phone.sync.known
        await phone.settle()
        // Put the phone back to what it knew before the answer.
        try JSONEncoder().encode(before).write(to: phone.folder.appending(path: "account.json"))
        phone.reopen()
        await phone.settle()
        #expect(phone.ledger.book.trades.count == 2)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 2)
        #expect(phone.sync.trouble == nil)
    }

    @Test func twoPhonesAtOnceKeepBothTradesAndTheSmallerRoom() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        let a = full(one)
        await one.signIn(trader)
        await two.signIn(trader)
        one.ledger.add(trade(-100, a, at: .now.addingTimeInterval(2)), promise: nil)
        two.ledger.add(trade(200, a, at: .now.addingTimeInterval(1)), promise: nil)
        await one.settle()
        await two.settle()
        await one.settle()
        #expect(same(one, two))
        #expect(
            one.ledger.book.trades.map(\.result) == [-100, 200, -100]
                && two.ledger.book.trades.map(\.result) == [-100, 200, -100]
        )
        #expect(one.ledger.book.accounts[0].room(on: day) == 500)
    }

    /// The other phone gets in between this phone reading and writing.
    @Test func aChangeThatLandsInBetweenIsNotOverwritten() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        let a = full(one)
        await one.signIn(trader)
        await two.signIn(trader)
        one.ledger.update(a.id) { $0.type(balance: 50_100, closed: false) }
        two.ledger.update(a.id) { $0.type(balance: 49_900, closed: false) }
        one.wire.before = { await two.settle() }
        await one.settle()
        await two.settle()
        #expect(one.ledger.book.accounts[0].balance == 49_900 && same(one, two))
    }

    /// Something is written while the phone is waiting for an answer.
    @Test func writingDuringASyncIsKept() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        let a = full(one)
        await one.signIn(trader)
        one.ledger.add(trade(-10, a), promise: nil)
        one.wire.before = { await MainActor.run { one.ledger.add(self.trade(-20, a), promise: nil) } }
        await one.settle()
        await two.signIn(trader)
        #expect(one.ledger.book.trades.count == 3 && same(one, two))
    }

    @Test func deletingAndEditing() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        _ = full(one)
        await one.signIn(trader)
        await two.signIn(trader)
        one.ledger.remove(one.ledger.book.trades[0])
        await one.settle()
        await two.settle()
        #expect(two.ledger.book.trades.isEmpty && same(one, two))
        // A deleted week note that was rewritten on the other phone comes back.
        one.ledger.change { $0.weeks = [] }
        two.ledger.change { $0.weeks[0].change = "one trade" }
        await one.settle()
        await two.settle()
        await one.settle()
        #expect(one.ledger.book.weeks.first?.change == "one trade" && same(one, two))
    }

    @Test func theFirstSignedCheckInStands() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        await one.signIn(trader)
        await two.signIn(trader)
        #expect(await one.sync.send(checkIns: true))
        #expect(await two.sync.send(checkIns: true))
        await one.finish()
        await two.finish()
        one.store.sign(checkIn(300, at: .now.addingTimeInterval(-600)))
        two.store.sign(checkIn(900))
        await two.settle()
        await one.settle()
        await two.settle()
        #expect(one.store.today(day).stop?.loss == 300 && two.store.today(day).stop?.loss == 300)
    }

    @Test func turningCheckInsOffTakesThemOutOfTheAccountOnly() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        _ = full(one)
        await one.signIn(trader)
        #expect(await one.sync.send(checkIns: true))
        await one.finish()
        await two.signIn(trader)
        #expect(await two.sync.send(checkIns: true))
        await two.finish()
        #expect(same(one, two, checkIns: true) && two.store.signed.count == 1)
        #expect(await one.sync.send(checkIns: false))
        await one.finish()
        await two.settle()
        #expect(one.store.signed.count == 1 && two.store.signed.count == 1)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").isEmpty)
        #expect(await one.sync.send(checkIns: true))
        await one.finish()
        #expect(try await trader.rows("journal_items?kind=eq.checkin").count == 1)
        one.wire.down = true
        #expect(await one.sync.send(checkIns: false) == false)
        #expect(one.sync.known?.checkIns == true)
    }

    @Test func aBookThatCannotBeReadDeletesNothing() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        _ = full(phone)
        await phone.signIn(trader)
        #expect(await phone.sync.send(checkIns: true))
        await phone.finish()
        try Data("not a book".utf8).write(to: phone.folder.appending(path: "ledger.json"))
        try FileManager.default.removeItem(at: phone.folder.appending(path: "check-ins.json"))
        phone.reopen()
        #expect(phone.ledger.book.trades.isEmpty && phone.store.signed.isEmpty)
        await phone.settle()
        #expect(
            phone.ledger.book.trades.count == 1 && phone.ledger.book.accounts.count == 1
                && phone.store.signed.count == 1
        )
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 1)
    }

    /// One file is locked and the rest are open. What it holds must not look deleted.
    @Test(arguments: ["ledger.json", "check-ins.json"])
    func nothingIsSentWhileAFileIsLocked(name: String) async throws {
        let trader = try await Person.make()
        let phone = Phone()
        _ = full(phone)
        await phone.signIn(trader)
        #expect(await phone.sync.send(checkIns: true))
        await phone.finish()
        let before = try await trader.rows("journal_items?body=not.is.null").count
        let calls = phone.wire.calls

        let lock = try LockedFile(phone.folder.appending(path: name))
        phone.reopen()
        await phone.settle()
        #expect(phone.sync.isOn && phone.wire.calls == calls)

        try lock.unlock()
        phone.reopen()
        await phone.settle()
        #expect(phone.ledger.book.trades.count == 1 && phone.store.signed.count == 1)
        #expect(try await trader.rows("journal_items?body=not.is.null").count == before)
    }

    @Test func deletingEverythingEmptiesTheAccountAndTheOtherPhone() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        _ = full(one)
        await one.signIn(trader)
        await two.signIn(trader)
        one.wire.down = true
        #expect(await one.sync.erase() == false)
        #expect(one.sync.isOn)
        one.wire.down = false
        one.ledger.add(Money(kind: .fee, amount: 1))
        one.sync.soon(after: 0)
        #expect(await one.sync.erase())
        one.ledger.erase()
        one.store.erase()
        #expect(!one.sync.isOn && one.sync.known == nil && one.wire.kept == nil)
        #expect(try await trader.rows("journal_items?body=not.is.null").isEmpty)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").isEmpty)
        await two.settle()
        #expect(two.ledger.book.trades.isEmpty && two.ledger.book.accounts.isEmpty)
        // Starting over in the same account works.
        _ = full(one)
        await one.signIn(trader)
        await two.settle()
        #expect(same(one, two) && two.ledger.book.trades.count == 1)
    }

    @Test func signingIn() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let phone = Phone()
        #expect(await phone.sync.signIn(trader.email, password: "wrong") == .wrong)
        phone.wire.down = true
        #expect(await phone.sync.signIn(trader.email, password: "correct horse") == .offline)
        phone.wire.down = false
        _ = full(phone)
        await phone.signIn(trader)
        await phone.sync.signOut()
        #expect(!phone.sync.isOn && phone.wire.kept == nil && phone.ledger.book.trades.count == 1)
        // One trader's journal never goes into another's account.
        #expect(await phone.sync.signIn(other.email, password: "correct horse") == .someoneElse(trader.email))
        #expect(try await other.rows("journal_items?select=key").isEmpty)
        phone.ledger.add(trade(5), promise: nil)
        await phone.signIn(trader)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 2)
    }

    @Test func anOldSignInIsRenewedAndAnEndedOneSaysSo() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        _ = full(phone)
        await phone.signIn(trader)
        let first = phone.wire.kept!
        phone.wire.kept!.until = .now
        phone.reopen()
        await phone.settle()
        #expect(phone.sync.trouble == nil && phone.wire.kept!.refresh != first.refresh)
        // The server says no to a sign-in that looked fine.
        phone.wire.kept!.access = "not.a.token"
        phone.reopen()
        await phone.settle()
        #expect(phone.sync.trouble == nil && phone.wire.kept!.access != "not.a.token")
        phone.wire.kept!.refresh = "gone"
        phone.wire.kept!.until = .now
        phone.reopen()
        await phone.settle()
        #expect(phone.sync.trouble == .signedOut && !phone.sync.isOn && phone.ledger.book.trades.count == 1)
        await phone.signIn(trader)
        #expect(phone.sync.trouble == nil)
    }

    @Test func aFreshInstallStartsSignedOut() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        await phone.signIn(trader)
        try FileManager.default.removeItem(at: phone.folder.appending(path: "account.json"))
        phone.reopen()
        #expect(!phone.sync.isOn && phone.wire.kept == nil)
    }

    /// The same account set up by hand on both phones before signing in.
    @Test func twoAccountsWithOneNameStayApart() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        _ = full(one)
        _ = full(two)
        await one.signIn(trader)
        await two.signIn(trader)
        await one.settle()
        #expect(
            Set(one.ledger.book.accounts.map(\.name)) == ["Topstep 50K Combine", "Topstep 50K Combine #2"]
                && same(one, two)
        )
        #expect(two.store.signed[0].account?.name == "Topstep 50K Combine #2")
    }

    /// More than Supabase gives in one answer.
    @Test func aLongJournal() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        let a = account()
        one.ledger.change { book in
            book.accounts = [a]
            book.trades = (0..<2300).map {
                trade($0 % 7 - 3, a, at: Date(timeIntervalSince1970: 1_790_000_000 + Double($0) * 300))
            }
        }
        await one.signIn(trader)
        await two.signIn(trader)
        #expect(one.sync.trouble == nil && two.ledger.book.trades.count == 2300 && same(one, two))
        #expect(two.ledger.book.trades.map(\.id) == one.ledger.book.trades.map(\.id))
    }

    /// A row from a newer app is left alone, not deleted.
    @Test func somethingThisVersionCannotRead() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        await phone.signIn(trader)
        let id = UUID().uuidString.lowercased()
        _ = try await Person.call(
            "rest/v1/rpc/sync_journal",
            [
                "since": 0,
                "changes": [
                    [
                        "kind": "trade", "key": id, "base": NSNull(),
                        "body": [
                            "market": "NQ", "side": "long", "tag": "aNewReason", "result": 1, "at": 0, "inPlan": true,
                        ],
                    ]
                ], "kinds": ["trade"],
            ],
            trader.access
        )
        #expect(phone.ledger.book.trades.isEmpty)
        await phone.settle()
        await phone.settle()
        #expect(phone.sync.trouble == nil && phone.ledger.book.trades.isEmpty)
        #expect(try await trader.rows("journal_items?kind=eq.trade&body=not.is.null").count == 1)
    }

    // MARK: Accounts

    private func name() -> String { "t_" + String(UUID().uuidString.lowercased().filter(\.isHexDigit).prefix(12)) }

    @Test func makingAnAccount() async throws {
        let phone = Phone()
        let username = name()
        _ = full(phone)
        #expect(await phone.sync.isTaken(username) == nil)
        let email = "\(username)@example.com"
        #expect(await phone.sync.signUp(username: username, email: email, password: "short") == .failed(.easyPassword))
        #expect(
            await phone.sync.signUp(username: username, email: "not an email", password: "correct horse")
                == .failed(.badEmail)
        )
        #expect(await phone.sync.signUp(username: username, email: email, password: "correct horse") == .signedIn)
        await phone.finish()
        #expect(phone.sync.isOn && phone.sync.known?.email == email)
        #expect(await phone.sync.isTaken(username) == .taken)
        #expect(
            await Phone().sync.signUp(username: name(), email: email, password: "correct horse") == .failed(.emailTaken)
        )
        // A phone that holds someone's journal doesn't make a second account.
        await phone.sync.signOut()
        #expect(
            await phone.sync.signUp(username: name(), email: "x\(email)", password: "correct horse")
                == .failed(.someoneElse(email))
        )
        #expect(Sync.username(" Big Loss_é-99 and more ") == "bigloss_99andmo")
    }

    @Test func anAccountThatHasToBeConfirmed() async throws {
        let phone = Phone(port: 54322)
        let username = name()
        let email = "\(username)@example.com"
        #expect(await phone.sync.signUp(username: username, email: email, password: "correct horse") == .checkEmail)
        #expect(!phone.sync.isOn && phone.sync.known == nil)
        #expect(await phone.sync.signIn(email, password: "correct horse") == .unconfirmed)
        _ = try await open(try await mail(to: email))
        #expect(await phone.sync.signIn(email, password: "correct horse") == nil)
    }

    /// The link in the newest email to someone.
    private func mail(to email: String) async throws -> URL {
        struct Found: Decodable {
            struct One: Decodable { var ID: String }
            var messages: [One]
        }
        struct Message: Decodable { var HTML: String }
        for _ in 0..<50 {
            let found = try JSONDecoder().decode(
                Found.self,
                from: try await URLSession.shared.data(
                    from: URL(string: "http://localhost:54324/api/v1/search?query=to:%22\(email)%22")!
                ).0
            )
            if let one = found.messages.first {
                let html = try JSONDecoder().decode(
                    Message.self,
                    from: try await URLSession.shared.data(
                        from: URL(string: "http://localhost:54324/api/v1/message/\(one.ID)")!
                    ).0
                ).HTML
                let link = try #require(html.firstMatch(of: #/href="([^"]+)"/#)).1
                return URL(string: link.replacingOccurrences(of: "&amp;", with: "&"))!
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw URLError(.timedOut)
    }

    final class Stay: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) { completionHandler(nil) }
    }

    /// Opens a link from an email and says where on the website it leads.
    private func open(_ link: URL) async throws -> String {
        let (_, response) = try await URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil).data(
            from: link
        )
        return try #require((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"))
    }

    /// From the phone to the email to the new password, the way the website's page does it.
    @Test func aForgottenPassword() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        #expect(await phone.sync.forgot(email: trader.email) == nil)
        #expect(await phone.sync.forgot(email: "nobody-\(trader.email)") == nil)
        let link = try await mail(to: trader.email)
        let landed = try await open(link)
        #expect(landed.hasPrefix("http://localhost:5173") && landed.contains("type=recovery"))
        let access = String(try #require(landed.firstMatch(of: #/access_token=([^&]+)/#)).1)
        _ = try await Person.call("auth/v1/user", ["password": "battery staple"], access, method: "PUT")
        #expect(await phone.sync.signIn(trader.email, password: "correct horse") == .wrong)
        #expect(await phone.sync.signIn(trader.email, password: "battery staple") == nil)
    }

    @Test func signingInWithAUsername() async throws {
        let username = name()
        let trader = try await Person.make(username)
        let phone = Phone()
        let no = await phone.sync.signIn(username, password: "wrong")
        #expect(no == .said("Wrong username or password. You can also sign in with your email."))
        #expect(await phone.sync.signIn(username.uppercased(), password: "correct horse") == nil)
        await phone.finish()
        #expect(
            phone.sync.known?.email == trader.email && phone.sync.known?.user == trader.id && phone.sync.trouble == nil
        )
        #expect(phone.wire.kept!.until > .now.addingTimeInterval(3000))
    }

    @Test func deletingTheAccount() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let phone = Phone()
        func upload(_ path: String, _ person: Person) async throws {
            var request = URLRequest(url: URL(string: "http://localhost:54321/storage/v1/object/\(path)")!)
            request.httpMethod = "POST"
            request.httpBody = Data([1, 2, 3])
            request.setValue("image/png", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(person.access)", forHTTPHeaderField: "Authorization")
            let (_, response) = try await URLSession.shared.data(for: request)
            #expect((response as? HTTPURLResponse)?.statusCode == 200)
        }
        func exists(_ path: String) async throws -> Bool {
            try await
                (URLSession.shared.data(from: URL(string: "http://localhost:54321/storage/v1/object/public/\(path)")!).1
                as? HTTPURLResponse)?.statusCode == 200
        }
        let id = trader.id.uuidString.lowercased()
        let theirs = "charts/\(other.id.uuidString.lowercased())/c.png"
        let files = ["avatars/\(id)/a.png", "charts/\(id)/b.png", "charts/posts/\(id)/c.png"]
        for file in files {
            try await upload(file, trader)
            #expect(try await exists(file))
        }
        try await upload(theirs, other)
        _ = full(phone)
        await phone.signIn(trader)
        phone.wire.down = true
        #expect(await phone.sync.deleteAccount() == false)
        #expect(phone.sync.isOn)
        phone.wire.down = false
        #expect(await phone.sync.deleteAccount())
        #expect(!phone.sync.isOn && phone.sync.known == nil && phone.ledger.book.trades.count == 1)
        for file in files { #expect(try await !exists(file)) }
        #expect(try await exists(theirs))
        #expect(try await other.rows("profiles?select=id&id=eq.\(id)").isEmpty)
        #expect(try await other.rows("profiles?select=id&id=eq.\(other.id)").count == 1)
        #expect(await phone.sync.signIn(trader.email, password: "correct horse") == .wrong)
        // A visitor can't delete anyone.
        #expect(
            String(
                decoding: try await Person.call("functions/v1/delete-account", ["user": other.id.uuidString], nil),
                as: UTF8.self
            ).contains("Sign in first")
        )
        // What stayed on the phone can go into a new account.
        #expect(await phone.sync.signUp(username: name(), email: trader.email, password: "correct horse") == .signedIn)
        await phone.finish()
        #expect(phone.sync.trouble == nil && phone.ledger.book.trades.count == 1)
    }

    /// One account can't fill the database, and a full journal doesn't get in anyone else's way.
    @Test func aJournalCanBeFull() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let id = trader.id.uuidString
        func add(_ count: Int, _ text: String, _ prefix: String) async throws -> String {
            let rows = (0..<count).map {
                ["user_id": id, "kind": "week", "key": "\(prefix)\($0)", "body": ["text": text]] as [String: Any]
            }
            return String(
                decoding: try await Person.call("rest/v1/journal_items?select=key", rows, trader.access).prefix(200),
                as: UTF8.self
            )
        }
        func full(_ reply: String) -> Bool { reply.contains("This journal is full") }
        let big = String(repeating: "x", count: 30_000)
        for part in 0..<9 { #expect(try await !full(add(100, big, "\(part)-"))) }
        #expect(try await full(add(150, big, "9-")))
        // Nothing of the refused part stayed, and making room works.
        #expect(try await trader.rows("journal_items?select=key&key=like.9-*").isEmpty)
        _ = try await Person.call("rest/v1/journal_items?key=like.0-*", nil, trader.access, method: "DELETE")
        #expect(try await !full(add(150, big, "9-")))
        #expect(try await full(add(100, big, "10-")))
        // Many tiny things count too.
        _ = try await Person.call("rest/v1/rpc/erase_journal", [String: String](), trader.access)
        #expect(try await !full(add(50_000, "", "a")))
        #expect(try await full(add(50_000, "", "b")))
        // The count is nobody's to see or change, and the next trader doesn't notice.
        #expect(try await trader.rows("journal_use?select=items").isEmpty)
        _ = try await Person.call(
            "rest/v1/journal_use?user_id=eq.\(id)",
            ["bytes": 0, "items": 0],
            trader.access,
            method: "PATCH"
        )
        #expect(try await full(add(50_000, "", "b")))
        let phone = Phone()
        _ = self.full(phone)
        await phone.signIn(other)
        #expect(phone.sync.trouble == nil)
        // The phone with the full journal keeps what it has, says it didn't work, and a full account can still be
        // deleted.
        let mine = Phone()
        _ = self.full(mine)
        await mine.signIn(trader)
        #expect(mine.ledger.book.trades.count == 1)
        #expect(await mine.sync.deleteAccount())
        #expect(try await other.rows("profiles?select=id&id=eq.\(id)").isEmpty)
    }

    // MARK: What was on the website

    @Test func websiteTradesComeDownAndDoNotCount() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        let id = trader.id.uuidString
        let rows: [[String: Any]] = (0..<1203).map {
            [
                "user_id": id, "symbol": "NQ", "pnl": -250.5, "reflection": "r\($0)",
                "created_at": "2026-12-\(10 + $0 % 20)T15:00:00.123Z",
            ]
        }
        _ = try await Person.call("rest/v1/entries", rows, trader.access)
        _ = try await Person.call(
            "rest/v1/entries",
            [
                ["user_id": id, "symbol": "ES", "trade_context": "backtest"],
                ["user_id": id, "symbol": "ES", "trade_context": "personal_sim"],
            ],
            trader.access
        )
        _ = full(phone)
        await phone.signIn(trader)
        let web = phone.sync.website.trades(besides: phone.ledger.book.trades)
        #expect(phone.sync.trouble == nil && web.count == 1204 && web.filter { $0.result == nil }.count == 1)
        #expect(web.contains { $0.result == -251 || $0.result == -250 })
        #expect(phone.ledger.book.trades.count == 1)
        let before = phone.wire.calls
        await phone.settle()
        #expect(phone.wire.calls == before + 1)
        phone.reopen()
        #expect(phone.sync.website.trades(besides: phone.ledger.book.trades).count == 1204)
        // A trade taken off the phone but shared on the website is the website's now.
        let mine = phone.ledger.book.trades[0]
        _ = try await Person.call(
            "rest/v1/entries?id=eq.\(mine.id)",
            ["is_public": true],
            trader.access,
            method: "PATCH"
        )
        phone.ledger.remove(mine)
        await phone.sync.now(everything: true)
        #expect(phone.sync.website.trades(besides: phone.ledger.book.trades).contains { $0.id == mine.id })
        #expect(await phone.sync.erase())
        #expect(phone.sync.website.trades(besides: []).isEmpty)
    }

    @Test func vaultAccountsAndRulesComeDown() async throws {
        let trader = try await Person.make()
        let one = Phone()
        let two = Phone()
        let id = trader.id.uuidString
        _ = try await Person.call(
            "rest/v1/prop_accounts",
            [
                [
                    "user_id": id, "firm_name": "Apex", "account_type": "50K", "account_size": 50_000,
                    "profit_target": 3_000, "max_drawdown": 5_000, "daily_drawdown": 1_000, "current_balance": 50_700,
                    "status": "active",
                ],
                [
                    "user_id": id, "firm_name": "topstep 50K", "account_type": "Combine", "account_size": 50_000,
                    "profit_target": 3_000, "max_drawdown": 2_000, "daily_drawdown": 2_500, "current_balance": 1,
                    "status": "active",
                ],
                [
                    "user_id": id, "firm_name": "Old", "account_type": "", "account_size": 50_000, "profit_target": 1,
                    "max_drawdown": 1, "daily_drawdown": 1, "current_balance": 1, "status": "failed",
                ],
            ],
            trader.access
        )
        _ = try await Person.call(
            "rest/v1/pinned_rules",
            [
                ["user_id": id, "body": "Second", "context": "log_trade", "is_pinned": true],
                ["user_id": id, "body": "First", "context": "global", "is_pinned": true],
                ["user_id": id, "body": "No", "context": "global", "is_pinned": false],
            ],
            trader.access
        )
        _ = full(one)
        await one.signIn(trader)
        #expect(one.sync.trouble == nil && one.sync.website.rules.map(\.body) == ["First", "Second"])
        #expect(one.ledger.book.accounts.map(\.name) == ["Topstep 50K Combine", "Apex 50K"])
        let apex = one.ledger.book.accounts[1]
        // 10% was the website's own guess, so the phone asks instead of trusting it.
        #expect(
            apex.rule == .unknown && apex.room(on: day) == nil && apex.maxLoss == 0 && apex.target == 3_000
                && apex.dailyLoss == 1_000 && apex.balance == 50_700
        )
        // Told its rules on one phone, and the other phone hears about that instead of the Vault's version.
        one.ledger.update(apex.id) { $0.setRule(.highestBalance, maxLoss: 2_000, lock: nil, highest: 51_000) }
        await one.settle()
        await two.signIn(trader)
        #expect(two.ledger.account(apex.id)?.rule == .highestBalance && same(one, two))
        // Removed on the phone, it stays removed, also on a phone that is new.
        one.ledger.change { $0.accounts.removeAll { $0.id == apex.id } }
        await one.sync.now(everything: true)
        one.reopen()
        await one.sync.now(everything: true)
        let three = Phone()
        await three.signIn(trader)
        #expect(one.ledger.account(apex.id) == nil && three.ledger.account(apex.id) == nil)
    }

    final class Rider: Companion {
        var synced = 0, erased = 0, forgotten: [Bool] = [], failure: Error?, saw = ""
        func sync(_ trader: Trader) async throws {
            synced += 1
            if let failure { throw failure }
            saw = String(decoding: try await trader.ask("rest/v1/profiles?select=id&id=eq.\(trader.id)"), as: UTF8.self)
        }
        func erase(_ trader: Trader) async throws {
            if let failure { throw failure }
            erased += 1
        }
        func forget(phoneToo: Bool) { forgotten.append(phoneToo) }
    }

    @Test func companionsTravelWithTheJournal() async throws {
        let trader = try await Person.make()
        let phone = Phone()
        let rider = Rider()
        phone.sync.companions = [rider]
        rider.failure = Server.Failure.broken(0)
        _ = full(phone)
        await phone.signIn(trader)
        #expect(phone.sync.trouble == .broken)
        #expect(try await trader.rows("journal_items?select=key").count > 3)
        #expect(await phone.sync.erase() == false)
        #expect(phone.sync.isOn)
        rider.failure = nil
        await phone.settle()
        #expect(phone.sync.trouble == nil && rider.saw.contains(trader.id.uuidString.lowercased()))
        #expect(await phone.sync.erase())
        #expect(rider.erased == 1 && rider.forgotten == [true])
    }
}

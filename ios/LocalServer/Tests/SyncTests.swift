import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import ThePit

/// The local server’s visitor key, signed with the throwaway secret in docker-compose.yml.
let localKey = "eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJyb2xlIjogImFub24iLCAiZXhwIjogNDEwMjQ0NDgwMH0.JgXXlQ2BVkisRuD2O7la1Z6iTKa-Z-jw1IZGhteBxbw"

/// Real sign-ins and a real database, on this machine only. Every test makes its own traders.
@MainActor final class Phone {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let defaults: UserDefaults
    var store: Store, ledger: Ledger, sync: Sync
    var wire = Wire()
    final class Wire { var down = false; var kept: Server.Session?; var calls = 0; var before: (() async -> Void)?; var after: (() async -> Void)? }

    init() {
        defaults = UserDefaults(suiteName: folder.lastPathComponent)!
        (store, ledger, sync) = Self.open(folder, defaults, wire)
    }

    private static func open(_ folder: URL, _ defaults: UserDefaults, _ wire: Wire) -> (Store, Ledger, Sync) {
        let server = Server(address: URL(string: "http://localhost:54321")!, key: localKey) { request in
            if wire.down { throw URLError(.notConnectedToInternet) }
            wire.calls += 1
            if request.url!.path.contains("sync_journal"), let before = wire.before { wire.before = nil; await before() }
            let answer = try await Server.overTheNetwork(request)
            if request.url!.path.contains("sync_journal"), let after = wire.after { wire.after = nil; await after() }
            return answer
        }
        let store = Store(defaults: defaults), ledger = Ledger(file: folder.appending(path: "ledger.json"))
        let secrets = Secrets(read: { wire.kept }, save: { wire.kept = $0; return true })
        return (store, ledger, Sync(server: server, file: folder.appending(path: "account.json"), secrets: secrets, store: store, ledger: ledger))
    }

    /// The app was closed and opened again.
    func reopen() { (store, ledger, sync) = Self.open(folder, defaults, wire) }

    func settle() async { await sync.now() }

    func signIn(_ trader: Trader) async { #expect(await sync.signIn(email: trader.email, password: "correct horse") == nil); await finish() }
    /// The first copy starts by itself after signing in.
    func finish() async {
        try? await Task.sleep(for: .milliseconds(50))
        while sync.busy { try? await Task.sleep(for: .milliseconds(20)) }
        await sync.now()
    }
}

struct Trader {
    var email: String, id: UUID, access: String

    static func make() async throws -> Trader {
        let email = "\(UUID().uuidString.lowercased())@example.com"
        let data = try await call("auth/v1/signup", ["email": email, "password": "correct horse"], nil)
        struct Made: Decodable { struct User: Decodable { var id: UUID }; var access_token: String; var user: User }
        let made = try JSONDecoder().decode(Made.self, from: data)
        return Trader(email: email, id: made.user.id, access: made.access_token)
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
        try JSONSerialization.jsonObject(with: await Self.call("rest/v1/\(query)", nil, visitor ? nil : access, method: "GET")) as? [[String: Any]] ?? []
    }
}

@MainActor @Suite(.serialized) struct SyncTests {
    let day = TradingDay()

    private func account(_ name: String = "Topstep 50K Combine", balance: Int = 50_200) -> PropAccount {
        PropAccount(name: name, start: 50_000, maxLoss: 2_000, rule: .highestClose, lock: 50_000, balance: balance, highest: 51_500)
    }

    private func trade(_ result: Int, _ account: PropAccount? = nil, at: Date = .now) -> Trade {
        Trade(at: at, result: result, side: .short, market: "MNQ", account: account?.id, inPlan: false, tag: .gettingBack, note: "too early")
    }

    private func checkIn(_ loss: Int = 300, at: Date = .now) -> CheckIn {
        var c = CheckIn(day: day)
        c.sleep = .sevenPlus; c.mood = .calm; c.push = .nothing; c.argument = .no; c.body = .high; c.keptGoingAfterBody = true
        c.account = Account(name: "Topstep 50K Combine", room: 700); c.stop = .init(loss: loss, trades: 3); c.setup = .openingRange; c.promise = .walkAway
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
        Journal(checkIns: checkIns ? a.store.signed : nil, book: a.ledger.book) == Journal(checkIns: checkIns ? b.store.signed : nil, book: b.ledger.book)
    }

    @Test func aNewPhoneGetsTheWholeJournalBack() async throws {
        let trader = try await Trader.make(), old = Phone(), new = Phone()
        _ = full(old)
        await old.signIn(trader); await new.signIn(trader)
        #expect(old.sync.trouble == nil && new.sync.trouble == nil)
        #expect(new.ledger.book.trades.count == 1 && same(old, new))
        #expect(new.ledger.book.accounts.first?.room(on: day) == 600)
        // Check-ins stay home until the trader says otherwise.
        #expect(new.store.signed.isEmpty)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").isEmpty)
        // Nothing left to say.
        let calls = old.wire.calls
        await old.settle()
        #expect(old.wire.calls == calls + 1)
        new.reopen(); await new.settle()
        #expect(same(old, new))
    }

    @Test func tradesShowOnTheWebsiteAndStayPrivate() async throws {
        let trader = try await Trader.make(), phone = Phone()
        let a = full(phone)
        await phone.signIn(trader)
        let rows = try await trader.rows("entries?select=*&user_id=eq.\(trader.id)")
        #expect(rows.count == 1)
        let row = rows[0]
        #expect(row["symbol"] as? String == "MNQ" && row["direction"] as? String == "short" && row["pnl"] as? Int == -100)
        #expect(row["tags"] as? [String] == ["unplanned", "revenge"] && row["trade_context"] as? String == "combine" && row["reflection"] as? String == "too early")
        #expect(row["is_public"] as? Bool == false)
        #expect(try await trader.rows("entries?select=id&id=eq.\(row["id"]!)", visitor: true).isEmpty)
        // Removed on the phone, gone from the website.
        phone.ledger.remove(phone.ledger.book.trades[0]); await phone.settle()
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").isEmpty)
        // Shared on the website, kept there.
        phone.ledger.add(trade(50, a), promise: nil); await phone.settle()
        _ = try await Trader.call("rest/v1/entries?user_id=eq.\(trader.id)", ["is_public": true, "reflection": "mine"], trader.access, method: "PATCH")
        phone.ledger.remove(phone.ledger.book.trades[0]); await phone.settle()
        #expect(try await trader.rows("entries?select=reflection&user_id=eq.\(trader.id)", visitor: true).first?["reflection"] as? String == "mine")
    }

    @Test func nobodyElseCanReadOrWriteIt() async throws {
        let trader = try await Trader.make(), other = try await Trader.make(), phone = Phone()
        _ = full(phone); await phone.signIn(trader); #expect(await phone.sync.send(checkIns: true)); await phone.finish()
        #expect(try await trader.rows("journal_items?select=key").count > 5)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").count == 1)
        #expect(try await other.rows("journal_items?select=key").isEmpty)
        #expect(try await trader.rows("journal_items?select=key", visitor: true).isEmpty)
        let forged = try await Trader.call("rest/v1/journal_items", ["user_id": trader.id.uuidString, "kind": "week", "key": "x", "rev": 1, "body": [:]], other.access)
        #expect(String(decoding: forged, as: UTF8.self).contains("42501"))
        let visitor = try await Trader.call("rest/v1/rpc/sync_journal", ["since": 0, "changes": [], "kinds": ["trade"]], nil)
        #expect(String(decoding: visitor, as: UTF8.self).contains("42501"))
    }

    /// Someone who knows a shared trade's id can't change or take over that trade.
    @Test func someoneElsesSharedTradeIsSafe() async throws {
        let trader = try await Trader.make(), other = try await Trader.make()
        let id = UUID().uuidString.lowercased()
        _ = try await Trader.call("rest/v1/entries", ["id": id, "user_id": trader.id.uuidString, "symbol": "NQ", "pnl": 10, "is_public": true], trader.access)
        for body in [["market": "ES", "side": "long", "result": -1, "at": 0, "inPlan": true] as Any, NSNull()] {
            _ = try await Trader.call("rest/v1/rpc/sync_journal", ["since": 0, "changes": [["kind": "trade", "key": id, "base": NSNull(), "body": body]], "kinds": ["trade"]], other.access)
        }
        #expect(try await trader.rows("entries?select=symbol,pnl&user_id=eq.\(trader.id)").first?["symbol"] as? String == "NQ")
    }

    @Test func workWithoutAConnectionIsSentLater() async throws {
        let trader = try await Trader.make(), phone = Phone(), other = Phone()
        let a = full(phone); await phone.signIn(trader)
        phone.wire.down = true
        phone.ledger.add(trade(-50, a), promise: .walkAway); await phone.settle()
        #expect(phone.sync.trouble == .offline && phone.sync.isOn)
        phone.reopen(); phone.wire.down = false; await phone.settle()
        #expect(phone.sync.trouble == nil)
        await other.signIn(trader)
        #expect(other.ledger.trades(on: day).count == 2 && other.ledger.lossesInARow(on: day) == 2 && other.ledger.book.hold != nil)
    }

    /// The answer never arrived, so the phone sends the same thing twice.
    @Test func aLostAnswerDoesNotDoubleATrade() async throws {
        let trader = try await Trader.make(), phone = Phone()
        let a = full(phone); await phone.signIn(trader)
        phone.ledger.add(trade(-50, a), promise: nil)
        let wire = phone.wire
        wire.after = { }
        let before = phone.sync.known
        await phone.settle()
        // Put the phone back to what it knew before the answer.
        try JSONEncoder().encode(before).write(to: phone.folder.appending(path: "account.json"))
        phone.reopen(); await phone.settle()
        #expect(phone.ledger.book.trades.count == 2)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 2)
        #expect(phone.sync.trouble == nil)
    }

    @Test func twoPhonesAtOnceKeepBothTradesAndTheSmallerRoom() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        let a = full(one); await one.signIn(trader); await two.signIn(trader)
        one.ledger.add(trade(-100, a, at: .now.addingTimeInterval(2)), promise: nil)
        two.ledger.add(trade(200, a, at: .now.addingTimeInterval(1)), promise: nil)
        await one.settle(); await two.settle(); await one.settle()
        #expect(same(one, two))
        #expect(one.ledger.book.trades.map(\.result) == [-100, 200, -100] && two.ledger.book.trades.map(\.result) == [-100, 200, -100])
        #expect(one.ledger.book.accounts[0].room(on: day) == 500)
    }

    /// The other phone gets in between this phone reading and writing.
    @Test func aChangeThatLandsInBetweenIsNotOverwritten() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        let a = full(one); await one.signIn(trader); await two.signIn(trader)
        one.ledger.update(a.id) { $0.type(balance: 50_100, closed: false) }
        two.ledger.update(a.id) { $0.type(balance: 49_900, closed: false) }
        one.wire.before = { await two.settle() }
        await one.settle(); await two.settle()
        #expect(one.ledger.book.accounts[0].balance == 49_900 && same(one, two))
    }

    /// Something is written while the phone is waiting for an answer.
    @Test func writingDuringASyncIsKept() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        let a = full(one); await one.signIn(trader)
        one.ledger.add(trade(-10, a), promise: nil)
        one.wire.before = { await MainActor.run { one.ledger.add(self.trade(-20, a), promise: nil) } }
        await one.settle(); await two.signIn(trader)
        #expect(one.ledger.book.trades.count == 3 && same(one, two))
    }

    @Test func deletingAndEditing() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        _ = full(one); await one.signIn(trader); await two.signIn(trader)
        one.ledger.remove(one.ledger.book.trades[0]); await one.settle(); await two.settle()
        #expect(two.ledger.book.trades.isEmpty && same(one, two))
        // A deleted week note that was rewritten on the other phone comes back.
        one.ledger.change { $0.weeks = [] }
        two.ledger.change { $0.weeks[0].change = "one trade" }
        await one.settle(); await two.settle(); await one.settle()
        #expect(one.ledger.book.weeks.first?.change == "one trade" && same(one, two))
    }

    @Test func theFirstSignedCheckInStands() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        await one.signIn(trader); await two.signIn(trader)
        #expect(await one.sync.send(checkIns: true)); #expect(await two.sync.send(checkIns: true))
        await one.finish(); await two.finish()
        one.store.sign(checkIn(300, at: .now.addingTimeInterval(-600))); two.store.sign(checkIn(900))
        await two.settle(); await one.settle(); await two.settle()
        #expect(one.store.today(day).stop?.loss == 300 && two.store.today(day).stop?.loss == 300)
    }

    @Test func turningCheckInsOffTakesThemOutOfTheAccountOnly() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        _ = full(one); await one.signIn(trader); #expect(await one.sync.send(checkIns: true)); await one.finish()
        await two.signIn(trader); #expect(await two.sync.send(checkIns: true)); await two.finish()
        #expect(same(one, two, checkIns: true) && two.store.signed.count == 1)
        #expect(await one.sync.send(checkIns: false)); await one.finish(); await two.settle()
        #expect(one.store.signed.count == 1 && two.store.signed.count == 1)
        #expect(try await trader.rows("journal_items?kind=eq.checkin").isEmpty)
        #expect(await one.sync.send(checkIns: true)); await one.finish()
        #expect(try await trader.rows("journal_items?kind=eq.checkin").count == 1)
        one.wire.down = true
        #expect(await one.sync.send(checkIns: false) == false)
        #expect(one.sync.known?.checkIns == true)
    }

    @Test func aBookThatCannotBeReadDeletesNothing() async throws {
        let trader = try await Trader.make(), phone = Phone()
        _ = full(phone); await phone.signIn(trader)
        #expect(await phone.sync.send(checkIns: true)); await phone.finish()
        try Data("not a book".utf8).write(to: phone.folder.appending(path: "ledger.json"))
        phone.defaults.removeObject(forKey: "check-in")
        phone.reopen()
        #expect(phone.ledger.book.trades.isEmpty && phone.store.signed.isEmpty)
        await phone.settle()
        #expect(phone.ledger.book.trades.count == 1 && phone.ledger.book.accounts.count == 1 && phone.store.signed.count == 1)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 1)
    }

    @Test func deletingEverythingEmptiesTheAccountAndTheOtherPhone() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        _ = full(one); await one.signIn(trader); await two.signIn(trader)
        one.wire.down = true
        #expect(await one.sync.erase() == false); #expect(one.sync.isOn)
        one.wire.down = false
        one.ledger.add(Money(kind: .fee, amount: 1)); one.sync.soon(after: 0)
        #expect(await one.sync.erase()); one.ledger.erase(); one.store.erase()
        #expect(!one.sync.isOn && one.sync.known == nil && one.wire.kept == nil)
        #expect(try await trader.rows("journal_items?body=not.is.null").isEmpty)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").isEmpty)
        await two.settle()
        #expect(two.ledger.book.trades.isEmpty && two.ledger.book.accounts.isEmpty)
        // Starting over in the same account works.
        _ = full(one); await one.signIn(trader); await two.settle()
        #expect(same(one, two) && two.ledger.book.trades.count == 1)
    }

    @Test func signingIn() async throws {
        let trader = try await Trader.make(), other = try await Trader.make(), phone = Phone()
        #expect(await phone.sync.signIn(email: trader.email, password: "wrong") == .wrong)
        phone.wire.down = true
        #expect(await phone.sync.signIn(email: trader.email, password: "correct horse") == .offline)
        phone.wire.down = false
        _ = full(phone); await phone.signIn(trader)
        await phone.sync.signOut()
        #expect(!phone.sync.isOn && phone.wire.kept == nil && phone.ledger.book.trades.count == 1)
        // One trader's journal never goes into another's account.
        #expect(await phone.sync.signIn(email: other.email, password: "correct horse") == .someoneElse(trader.email))
        #expect(try await other.rows("journal_items?select=key").isEmpty)
        phone.ledger.add(trade(5), promise: nil)
        await phone.signIn(trader)
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id)").count == 2)
    }

    @Test func anOldSignInIsRenewedAndAnEndedOneSaysSo() async throws {
        let trader = try await Trader.make(), phone = Phone()
        _ = full(phone); await phone.signIn(trader)
        let first = phone.wire.kept!
        phone.wire.kept!.until = .now; phone.reopen(); await phone.settle()
        #expect(phone.sync.trouble == nil && phone.wire.kept!.refresh != first.refresh)
        // The server says no to a sign-in that looked fine.
        phone.wire.kept!.access = "not.a.token"; phone.reopen(); await phone.settle()
        #expect(phone.sync.trouble == nil && phone.wire.kept!.access != "not.a.token")
        phone.wire.kept!.refresh = "gone"; phone.wire.kept!.until = .now; phone.reopen(); await phone.settle()
        #expect(phone.sync.trouble == .signedOut && !phone.sync.isOn && phone.ledger.book.trades.count == 1)
        await phone.signIn(trader)
        #expect(phone.sync.trouble == nil)
    }

    @Test func aFreshInstallStartsSignedOut() async throws {
        let trader = try await Trader.make(), phone = Phone()
        await phone.signIn(trader)
        try FileManager.default.removeItem(at: phone.folder.appending(path: "account.json"))
        phone.reopen()
        #expect(!phone.sync.isOn && phone.wire.kept == nil)
    }

    /// The same account set up by hand on both phones before signing in.
    @Test func twoAccountsWithOneNameStayApart() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        _ = full(one); _ = full(two)
        await one.signIn(trader); await two.signIn(trader); await one.settle()
        #expect(Set(one.ledger.book.accounts.map(\.name)) == ["Topstep 50K Combine", "Topstep 50K Combine #2"] && same(one, two))
        #expect(two.store.signed[0].account?.name == "Topstep 50K Combine #2")
    }

    /// More than Supabase gives in one answer.
    @Test func aLongJournal() async throws {
        let trader = try await Trader.make(), one = Phone(), two = Phone()
        let a = account()
        one.ledger.change { book in
            book.accounts = [a]
            book.trades = (0..<2300).map { trade($0 % 7 - 3, a, at: Date(timeIntervalSince1970: 1_790_000_000 + Double($0) * 300)) }
        }
        await one.signIn(trader); await two.signIn(trader)
        #expect(one.sync.trouble == nil && two.ledger.book.trades.count == 2300 && same(one, two))
        #expect(two.ledger.book.trades.map(\.id) == one.ledger.book.trades.map(\.id))
    }

    /// A row from a newer app is left alone, not deleted.
    @Test func somethingThisVersionCannotRead() async throws {
        let trader = try await Trader.make(), phone = Phone()
        await phone.signIn(trader)
        let id = UUID().uuidString.lowercased()
        _ = try await Trader.call("rest/v1/rpc/sync_journal", ["since": 0, "changes": [["kind": "trade", "key": id, "base": NSNull(), "body": ["market": "NQ", "side": "long", "tag": "aNewReason", "result": 1, "at": 0, "inPlan": true]]], "kinds": ["trade"]], trader.access)
        #expect(phone.ledger.book.trades.isEmpty)
        await phone.settle(); await phone.settle()
        #expect(phone.sync.trouble == nil && phone.ledger.book.trades.isEmpty)
        #expect(try await trader.rows("journal_items?kind=eq.trade&body=not.is.null").count == 1)
    }
}

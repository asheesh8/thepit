import Foundation
import Testing

@testable import ThePit

/// A phone with strategies on it.
@MainActor private final class Desk {
    let phone = Phone()
    var playbook: Playbook
    private var file: URL { phone.folder.appending(path: "playbook.json") }

    init() {
        playbook = Playbook(file: phone.folder.appending(path: "playbook.json"))
        phone.sync.companions = [playbook]
    }

    func reopen() {
        phone.reopen()
        playbook = Playbook(file: file)
        phone.sync.companions = [playbook]
    }
    /// As if a while had passed, so it asks the server even with nothing new here.
    func settle() async {
        playbook.asked = nil
        await phone.settle()
    }

    /// One strategy with two tests and a write-up.
    func fill() -> Strategy {
        let s = Strategy(name: "London sweep", words: [.setup: "a sweep of London low", .risk: "$100"])
        playbook.put(s)
        playbook.set(desk: .init(market: "MNQ", side: .short, risk: 100), for: s.id)
        playbook.log(2, for: s.id)
        playbook.log(-1, for: s.id)
        playbook.put(WriteUp(strategy: s.id, title: "2 tests", body: "it works", tests: 2, next: "20 more"))
        return s
    }
}

@MainActor @Suite(.serialized) struct PlaybookSyncTests {
    private func web(_ table: String, _ id: UUID, _ change: [String: Any], _ trader: Person) async throws {
        _ = try await Person.call("rest/v1/\(table)?id=eq.\(id.key)", change, trader.access, method: "PATCH")
    }

    @Test func itShowsOnTheWebsiteAndOnANewPhone() async throws {
        let trader = try await Person.make()
        let old = Desk()
        let new = Desk()
        let s = old.fill()
        await old.phone.signIn(trader)
        #expect(old.phone.sync.trouble == nil)
        let strategy = try await trader.rows("strategies?select=*&user_id=eq.\(trader.id.key)")
        let tests = try await trader.rows("entries?select=*&user_id=eq.\(trader.id.key)&order=pnl")
        let notes = try await trader.rows("backtest_reflections?select=*&user_id=eq.\(trader.id.key)")
        #expect(
            strategy.count == 1 && strategy[0]["setup_conditions"] as? String == "a sweep of London low"
                && strategy[0]["is_public"] as? Bool == false && strategy[0]["mantra"] as? String == ""
        )
        #expect(
            tests.map { $0["pnl"] as? Int } == [-100, 200] && tests[0]["trade_context"] as? String == "backtest"
                && tests[0]["direction"] as? String == "short" && tests[0]["strategy_id"] as? String == s.id.key
        )
        #expect(notes[0]["sample_size"] as? Int == 2 && notes[0]["next_follow_through"] as? String == "20 more")
        #expect(try await trader.rows("strategies?select=id", visitor: true).isEmpty)
        // None of it counts as a trade on the phone.
        #expect(old.phone.ledger.book.trades.isEmpty)

        await new.phone.signIn(trader)
        #expect(
            new.playbook.book.strategies.first?.words == s.words
                && new.playbook.tests(of: s.id).compactMap(\.multiple).sorted() == [-1, 2]
        )
        #expect(new.playbook.writeUps(of: s.id).first?.body == "it works")
        #expect(abs(new.playbook.book.strategies[0].at.timeIntervalSince(s.at)) < 0.01)
        // Nothing left to say, and nothing asked.
        let calls = new.phone.wire.calls
        await new.phone.settle()
        #expect(new.phone.wire.calls == calls + 1)
    }

    @Test func whatIsAlreadyOnTheWebsiteComesDown() async throws {
        let trader = try await Person.make()
        let d = Desk()
        let id = UUID()
        _ = try await Person.call(
            "rest/v1/strategies",
            ["id": id.key, "user_id": trader.id.key, "name": "Web one", "setup_conditions": "Line one\nLine two"],
            trader.access
        )
        _ = try await Person.call(
            "rest/v1/entries",
            [
                [
                    "user_id": trader.id.key, "symbol": "NQ", "pnl": 12.5, "trade_context": "backtest",
                    "strategy_id": id.key, "mindset_rating": 7,
                ],
                [
                    "user_id": trader.id.key, "symbol": "ES", "pnl": 5, "trade_context": "funded",
                    "strategy_id": id.key, "mindset_rating": 3,
                ],
            ],
            trader.access
        )
        await d.phone.signIn(trader)
        #expect(d.playbook.book.strategies.first?.words[.setup] == "Line one\nLine two")
        #expect(
            d.playbook.book.tests.count == 1 && d.playbook.book.tests.first?.result == 12.5
                && d.playbook.book.tests.first?.multiple == nil
        )
        // What the phone doesn't know about is left alone.
        d.playbook.edit(test: try #require(d.playbook.book.tests.first).id) { $0.note = "ok" }
        await d.settle()
        let row = try await trader.rows("entries?select=*&user_id=eq.\(trader.id.key)&trade_context=eq.backtest")[0]
        #expect(row["mindset_rating"] as? Int == 7 && row["reflection"] as? String == "ok")
    }

    @Test func bothSidesChangeDifferentLines() async throws {
        let trader = try await Person.make()
        let d = Desk()
        let s = d.fill()
        await d.phone.signIn(trader)
        try await web("strategies", s.id, ["entry_rules": "from the web", "is_public": true], trader)
        d.playbook.edit(s.id) { $0.words[.stop] = "from the phone" }
        await d.settle()
        #expect(d.playbook.book.strategies[0].words[.entry] == "from the web" && d.playbook.book.strategies[0].shared)
        let row = try await trader.rows("strategies?select=*&user_id=eq.\(trader.id.key)")[0]
        #expect(
            row["stop_rules"] as? String == "from the phone" && row["entry_rules"] as? String == "from the web"
                && row["is_public"] as? Bool == true
        )
    }

    @Test func deletingOnEitherSide() async throws {
        let trader = try await Person.make()
        let one = Desk()
        let two = Desk()
        let s = one.fill()
        await one.phone.signIn(trader)
        await two.phone.signIn(trader)
        let first = one.playbook.book.tests[0].id
        _ = try await Person.call("rest/v1/entries?id=eq.\(first.key)", nil, trader.access, method: "DELETE")
        await one.settle()
        #expect(one.playbook.book.tests.count == 1)
        // A write-up rewritten on one phone while its strategy goes on the other can't come back without it.
        two.playbook.put(
            {
                var w = two.playbook.book.writeUps[0]
                w.body = "new"
                return w
            }()
        )
        one.playbook.remove(strategy: s.id)
        await one.settle()
        await two.settle()
        await one.settle()
        #expect(
            one.playbook.book.strategies.isEmpty && two.playbook.book.strategies.isEmpty
                && two.playbook.book.writeUps.isEmpty && two.playbook.book.tests.isEmpty
        )
        #expect(one.phone.sync.trouble == nil && two.phone.sync.trouble == nil)
        #expect(try await trader.rows("strategies?select=id&user_id=eq.\(trader.id.key)").isEmpty)
    }

    @Test func workWithoutAConnectionAndAPhoneThatForgets() async throws {
        let trader = try await Person.make()
        let d = Desk()
        let s = d.fill()
        await d.phone.signIn(trader)
        d.phone.wire.down = true
        d.playbook.log(3, for: s.id)
        await d.settle()
        #expect(d.phone.sync.trouble == .offline)
        d.reopen()
        d.phone.wire.down = false
        await d.settle()
        #expect(try await trader.rows("entries?select=id&user_id=eq.\(trader.id.key)").count == 3)
        // A file that can't be read deletes nothing.
        try Data("not a book".utf8).write(to: d.phone.folder.appending(path: "playbook.json"))
        d.reopen()
        #expect(d.playbook.book.strategies.isEmpty)
        await d.settle()
        #expect(d.playbook.book.tests.count == 3 && d.playbook.book.strategies.count == 1)
    }

    @Test func aTradeCarriesItsStrategy() async throws {
        let trader = try await Person.make()
        let d = Desk()
        let s = d.fill()
        let other = try await Person.make()
        let theirs = Desk()
        let t = theirs.fill()
        await theirs.phone.signIn(other)
        await d.phone.signIn(trader)
        var trade = Trade(result: 40, side: .long, market: "MNQ")
        trade.strategy = s.id
        d.phone.ledger.add(trade, promise: nil)
        await d.settle()
        func linked() async throws -> String? {
            try await trader.rows("entries?select=strategy_id&user_id=eq.\(trader.id.key)&id=eq.\(trade.id.key)")[0][
                "strategy_id"
            ] as? String
        }
        #expect(try await linked() == s.id.key)
        d.phone.ledger.change { $0.trades[0].strategy = nil }
        await d.settle()
        #expect(try await linked() == nil)
        // Someone else's strategy is never linked.
        d.phone.ledger.change { $0.trades[0].strategy = t.id }
        await d.settle()
        #expect(try await linked() == nil)
        // A real trade never comes back as a test.
        #expect(d.playbook.book.tests.count == 2)
    }

    @Test func sharingAndCopying() async throws {
        let trader = try await Person.make()
        let other = try await Person.make()
        let d = Desk()
        let reader = Desk()
        let s = d.fill()
        await d.phone.signIn(trader)
        await reader.phone.signIn(other)
        let asker = reader.phone.sync.trader
        #expect(try await Playbook.shared(s.id, asker).isEmpty)
        d.playbook.edit(s.id) { $0.shared = true }
        await d.settle()
        #expect(try await Playbook.shared(nil, asker).contains { $0.id == s.id && $0.owner == trader.id })
        #expect(try await Playbook.shared(by: trader.id, asker).map(\.id) == [s.id])
        #expect(try await Playbook.shared(by: other.id, asker).isEmpty)
        let found = try #require(try await Playbook.shared(s.id, asker).first)
        let copy = reader.playbook.copy(found.strategy)
        await reader.settle()
        let row = try await other.rows("strategies?select=*&user_id=eq.\(other.id.key)")[0]
        #expect(
            row["source_strategy_id"] as? String == s.id.key && row["is_public"] as? Bool == false
                && row["name"] as? String == copy.name
        )
        // Copied, and the first one deleted before this phone had a connection.
        let late = reader.playbook.copy(found.strategy)
        d.playbook.remove(strategy: s.id)
        await d.settle()
        await reader.settle()
        #expect(reader.phone.sync.trouble == nil)
        #expect(try await other.rows("strategies?select=id&id=eq.\(late.id.key)").count == 1)
        // Tests and write-ups of a shared strategy stay private.
        #expect(try await other.rows("backtest_reflections?select=id").isEmpty)
    }

    @Test func deletingEverythingLeavesWhatWasWrittenOnTheWebsite() async throws {
        let trader = try await Person.make()
        let d = Desk()
        _ = try await Person.call("rest/v1/strategies", ["user_id": trader.id.key, "name": "Web one"], trader.access)
        _ = d.fill()
        await d.phone.signIn(trader)
        #expect(await d.phone.sync.erase())
        d.phone.ledger.erase()
        d.playbook.erase()
        #expect(
            try await trader.rows("strategies?select=name&user_id=eq.\(trader.id.key)").map { $0["name"] as? String }
                == ["Web one"]
        )
        #expect(
            try await trader.rows("entries?select=id&user_id=eq.\(trader.id.key)").isEmpty
                && d.playbook.book == Playbook.Book()
        )
    }

    /// More than the server gives in one answer.
    @Test func thousandsOfTests() async throws {
        let trader = try await Person.make()
        let one = Desk()
        let two = Desk()
        let s = one.fill()
        one.playbook.change { book in
            book.tests += (0..<2300).map {
                TestTrade(strategy: s.id, market: "ES", result: Double($0 % 5 - 2), risk: 1)
            }
        }
        await one.phone.signIn(trader)
        await two.phone.signIn(trader)
        #expect(one.phone.sync.trouble == nil && two.playbook.book.tests.count == 2302)
    }
}

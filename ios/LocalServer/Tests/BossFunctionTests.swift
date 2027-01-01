import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import ThePit

/// The app's own code against the real Pit Boss function, a real sign-in and a real database, all on this machine.
/// The AI is a stand-in that answers with what it was given.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PIT_BOSS"] == "1")) struct BossFunctionTests {
    private func ready(_ trader: Trader) async -> (Phone, PitBoss, PitBoss.Subject) {
        let phone = Phone(), trade = Trade(result: -100, market: "MNQ", note: "never to be sent")
        phone.ledger.change { $0.trades = [trade] }
        await phone.signIn(trader)
        let boss = PitBoss(file: phone.folder.appending(path: "pit-boss.json"), sync: phone.sync, ledger: phone.ledger)
        boss.agree()
        return (phone, boss, .trade(trade.id))
    }

    @Test func onlyTheWordsOnThePageReachTheAI() async throws {
        let trader = try await Trader.make(), (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(trade, words: "I lost $100 short MNQ. I “chased” it.") == nil)
        let critique = try #require(boss.critique(trade))
        #expect(critique.parts.verdict == "You chased it.")
        #expect(critique.text.contains("about one trade") && critique.text.contains("<notes>\nI lost $100 short MNQ. I “chased” it.\n</notes>"))
        // Not the saved trade, and not who is asking.
        #expect(!critique.text.contains("never to be sent") && !critique.text.contains(trader.email) && !critique.text.contains(trader.id.key))
        // The longest day the app will send.
        #expect(await boss.ask(trade, words: String(repeating: "é", count: PitBoss.limit)) == nil)
    }

    @Test func aBadReplyIsNeverShown() async throws {
        let trader = try await Trader.make(), (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(trade, words: "the AI is cut off") == .broken)
        #expect(await boss.ask(trade, words: "the AI is down") == .broken)
        #expect(boss.critiques.isEmpty)
    }

    @Test func aSignInTheServerNoLongerTakesIsRenewed() async throws {
        let trader = try await Trader.make(), (phone, _, trade) = await ready(trader)
        phone.wire.kept!.access = "not.a.token"; phone.reopen()
        let boss = PitBoss(file: phone.folder.appending(path: "pit-boss.json"), sync: phone.sync, ledger: phone.ledger)
        #expect(await boss.ask(trade, words: "x") == nil)
    }

    @Test func twentyADayAndThenItSaysSo() async throws {
        let trader = try await Trader.make(), (_, boss, trade) = await ready(trader)
        for _ in 0..<20 { #expect(await boss.ask(trade, words: "x") == nil) }
        #expect(await boss.ask(trade, words: "x") == .enough)
        // Someone else still can.
        let (_, other, theirs) = await ready(try await Trader.make())
        #expect(await other.ask(theirs, words: "x") == nil)
    }
}

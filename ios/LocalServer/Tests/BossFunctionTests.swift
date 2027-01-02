import Foundation
import Testing

@testable import ThePit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The app's own code against the real Pit Boss function, a real sign-in and a real database, all on this machine.
/// The AI is a stand-in that answers with what it was given.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PIT_BOSS"] == "1"))
struct BossFunctionTests {
    private func ready(_ trader: Person) async -> (Phone, PitBoss, PitBoss.Subject) {
        let phone = Phone()
        let trade = Trade(result: -100, market: "MNQ", note: "never to be sent")
        phone.ledger.change { $0.trades = [trade] }
        await phone.signIn(trader)
        let boss = PitBoss(file: phone.folder.appending(path: "pit-boss.json"), sync: phone.sync, ledger: phone.ledger)
        boss.agree()
        return (phone, boss, .trade(trade.id))
    }

    @Test func onlyTheWordsOnThePageReachTheAI() async throws {
        let trader = try await Person.make()
        let (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(about: trade, words: "I lost $100 short MNQ. I “chased” it.") == nil)
        let critique = try #require(boss.critique(of: trade))
        #expect(
            critique.parts?.verdict == "You chased it." && critique.parts?.right == "You logged it."
                && critique.parts?.next == "Wait for the sweep."
        )
        #expect(
            critique.text.contains("about one trade")
                && critique.text.contains("<notes>\nI lost $100 short MNQ. I “chased” it.\n</notes>")
        )
        // Not the saved trade, and not who is asking.
        #expect(
            !critique.text.contains("never to be sent") && !critique.text.contains(trader.email)
                && !critique.text.contains(trader.id.key)
        )
        // The longest day the app will send.
        #expect(await boss.ask(about: trade, words: String(repeating: "é", count: PitBoss.characterLimit)) == nil)
    }

    @Test func aBadReplyIsNeverShown() async throws {
        let trader = try await Person.make()
        let (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(about: trade, words: "the AI is cut off") == .cannotAnswer)
        #expect(await boss.ask(about: trade, words: "the AI is down") == .cannotAnswer)
        #expect(await boss.ask(about: trade, words: "half an answer") == .cannotAnswer)
        #expect(boss.critiques.isEmpty)
    }

    @Test func someoneInTroubleGetsKindWordsAndNoCritique() async throws {
        let trader = try await Person.make()
        let (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(about: trade, words: "in real trouble") == nil)
        let critique = try #require(boss.critique(of: trade))
        #expect(
            critique.parts == nil
                && critique.paragraphs == ["This matters more than any trade.", "Talk to someone you trust."]
        )
    }

    @Test func praiseIsLeftOutWhenThereIsNone() async throws {
        let trader = try await Person.make()
        let (_, boss, trade) = await ready(trader)
        #expect(await boss.ask(about: trade, words: "nothing to praise") == nil)
        #expect(boss.critique(of: trade)?.parts?.reasons.count == 1)
    }

    @Test func aSignInTheServerNoLongerTakesIsRenewed() async throws {
        let trader = try await Person.make()
        let (phone, _, trade) = await ready(trader)
        phone.wire.kept!.access = "not.a.token"
        phone.reopen()
        let boss = PitBoss(file: phone.folder.appending(path: "pit-boss.json"), sync: phone.sync, ledger: phone.ledger)
        #expect(await boss.ask(about: trade, words: "x") == nil)
    }

    @Test func twentyADayAndThenItSaysSo() async throws {
        let trader = try await Person.make()
        let (_, boss, trade) = await ready(trader)
        for _ in 0..<20 { #expect(await boss.ask(about: trade, words: "x") == nil) }
        #expect(await boss.ask(about: trade, words: "x") == .doneForToday)
        // Someone else still can.
        let (_, other, theirs) = await ready(try await Person.make())
        #expect(await other.ask(about: theirs, words: "x") == nil)
    }
}

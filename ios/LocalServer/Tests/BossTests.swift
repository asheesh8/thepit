import Foundation
import Testing

@testable import ThePit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Pit Boss against a stand-in server: what is asked, when, and what is kept.
@MainActor @Suite(.serialized) struct BossTests {
    @MainActor final class Desk {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let ledger: Ledger, sync: Sync
        var boss: PitBoss
        var asked: [[String: String]] = [], tokens: [String] = []
        /// What the server says next, in order. The last one repeats.
        var answers: [(Int, String)] = [
            (
                200,
                #"{"text":"You chased it.\n\nYou know better.\n\nWait.","parts":{"verdict":"You chased it.","happened":"You know better.","next":"Wait."}}"#
            )
        ]
        var during: (() async -> Void)?
        var down = false

        init(signedIn: Bool = true) {
            final class Box { weak var desk: Desk? }
            let box = Box()
            let server = Server(address: URL(string: "https://example.invalid")!, key: "public") { request in
                try await box.desk!.answer(request)
            }
            ledger = Ledger(file: folder.appending(path: "ledger.json"))
            // Written once and opened again, because a brand new book never tidies.
            ledger.change { $0.doneCount = 0 }
            let opened = Ledger(file: folder.appending(path: "ledger.json"))
            let file = folder.appending(path: "account.json")
            let user = UUID()
            if signedIn { try! JSONEncoder().encode(Sync.Known(user: user, email: "a@example.com")).write(to: file) }
            let session = Server.Session(
                user: user,
                email: "a@example.com",
                access: "old",
                refresh: "r",
                until: .distantFuture
            )
            sync = Sync(
                server: server,
                file: file,
                secrets: Secrets(read: { session }, save: { _ in true }),
                store: CheckInStore(
                    file: folder.appending(path: "check-ins.json"),
                    defaults: UserDefaults(suiteName: folder.lastPathComponent)!
                ),
                ledger: opened
            )
            book = opened
            boss = PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: opened)
            box.desk = self
        }
        let book: Ledger

        func reopen() { boss = PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: book) }

        private func answer(_ request: URLRequest) async throws -> (Data, Int) {
            if down { throw URLError(.notConnectedToInternet) }
            if request.url!.path.hasSuffix("token") {
                return (
                    Data(
                        #"{"access_token":"new","refresh_token":"r2","expires_in":3600,"user":{"id":"\#(UUID().uuidString)"}}"#
                            .utf8
                    ), 200
                )
            }
            #expect(
                request.url!.path == "/functions/v1/pit-boss" && request.value(forHTTPHeaderField: "apikey") == "public"
            )
            asked.append(try JSONDecoder().decode([String: String].self, from: request.httpBody!))
            tokens.append(request.value(forHTTPHeaderField: "Authorization")!)
            if let during { await during() }
            let (status, body) = answers.count > 1 ? answers.removeFirst() : answers[0]
            return (Data(body.utf8), status)
        }

        func trade() -> PitBoss.Subject {
            let trade = Trade(result: -100, market: "MNQ")
            book.change { $0.trades.append(trade) }
            return .trade(trade.id)
        }
    }

    @Test func nothingIsSentBeforeTheTraderAgrees() async {
        let desk = Desk()
        let trade = desk.trade()
        #expect(await desk.boss.ask(about: trade, words: "I lost $100.") == .cannotAnswer)
        #expect(desk.asked.isEmpty)
        desk.boss.agree()
        #expect(await desk.boss.ask(about: trade, words: "I lost $100.") == nil)
        // The words on the page and what kind of thing it is. Nothing else.
        #expect(desk.asked == [["about": "trade", "words": "I lost $100."]])
        let critique = desk.boss.critique(of: trade)
        #expect(critique?.words == "I lost $100." && critique?.parts?.verdict == "You chased it.")
        // Nothing to praise, so there is no line about it.
        #expect(critique?.parts?.reasons.map(\.label) == ["What happened"])
        desk.reopen()
        #expect(desk.boss.hasAgreed && desk.boss.critique(of: trade) == critique && desk.asked.count == 1)
    }

    @Test func troubleIsSaidPlainly() async {
        let desk = Desk()
        let trade = desk.trade()
        desk.boss.agree()
        for (status, body, trouble) in [
            (429, "{}", PitBoss.Trouble.doneForToday), (502, "{}", .cannotAnswer), (400, "{}", .cannotAnswer),
            (200, "{}", .cannotAnswer), (200, #"{"text":"  "}"#, .cannotAnswer),
            (200, #"{"text":"x","parts":{"verdict":"Half."}}"#, .cannotAnswer),
        ] {
            desk.answers = [(status, body)]
            #expect(await desk.boss.ask(about: trade, words: "x") == trouble)
            #expect(desk.boss.critique(of: trade) == nil && desk.boss.subjectBeingRead == nil)
        }
        desk.down = true
        #expect(await desk.boss.ask(about: trade, words: "x") == .offline)
        let before = desk.asked.count
        #expect(
            await desk.boss.ask(about: trade, words: String(repeating: "x", count: PitBoss.characterLimit + 1))
                == .cannotAnswer
        )
        #expect(desk.asked.count == before)
        let out = Desk(signedIn: false)
        let other = out.trade()
        out.boss.agree()
        #expect(await out.boss.ask(about: other, words: "x") == .signedOut && out.asked.isEmpty)
    }

    @Test func anOldSignInIsRenewedOnce() async {
        let desk = Desk()
        let trade = desk.trade()
        desk.boss.agree()
        desk.answers = [(401, "{}"), (200, #"{"text":"Fine."}"#)]
        #expect(await desk.boss.ask(about: trade, words: "x") == nil)
        #expect(desk.tokens == ["Bearer old", "Bearer new"])
    }

    @Test func anAnswerGoesWithItsTrade() async {
        let desk = Desk()
        let trade = desk.trade()
        let day = PitBoss.Subject.day(TradingDay())
        desk.boss.agree()
        _ = await desk.boss.ask(about: trade, words: "x")
        _ = await desk.boss.ask(about: day, words: "y")
        #expect(desk.boss.critiques.count == 2 && desk.asked.last?["about"] == "day")
        desk.book.change { $0.trades = [] }
        desk.boss.forgetDeletedSubjects()
        #expect(desk.boss.critiques.isEmpty)
        // Removed while it was being read.
        let second = desk.trade()
        desk.during = { desk.book.change { $0.trades = [] } }
        #expect(await desk.boss.ask(about: second, words: "x") == nil)
        #expect(desk.boss.critiques.isEmpty)
    }

    @Test func deletingWhileItReadsKeepsNothing() async {
        let desk = Desk()
        let trade = desk.trade()
        desk.boss.agree()
        desk.during = {
            // One at a time.
            #expect(await desk.boss.ask(about: trade, words: "x") == .cannotAnswer)
            desk.boss.erase()
        }
        #expect(await desk.boss.ask(about: trade, words: "x") == nil)
        #expect(
            desk.asked.count == 1 && !desk.boss.hasAgreed && desk.boss.critiques.isEmpty
                && desk.boss.subjectBeingRead == nil
        )
        desk.reopen()
        #expect(!desk.boss.hasAgreed && desk.boss.critiques.isEmpty)
    }

    /// An iPhone that restarted can't open the file yet. Saving then would write over every answer.
    @Test func aLockedFileIsNeverWrittenOver() async throws {
        let desk = Desk()
        let trade = desk.trade()
        desk.boss.agree()
        #expect(await desk.boss.ask(about: trade, words: "x") == nil)

        // A folder in the file's place can't be read as a file, like a locked one.
        let file = desk.folder.appending(path: "pit-boss.json")
        let moved = desk.folder.appending(path: "moved.json")
        try FileManager.default.moveItem(at: file, to: moved)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        desk.reopen()
        #expect(!desk.boss.hasAgreed)
        desk.boss.agree()
        #expect(desk.boss.saveFailed)

        try FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: moved, to: file)
        desk.boss.openIfLocked()
        #expect(desk.boss.hasAgreed && desk.boss.critique(of: trade)?.words == "x")
    }

    /// Kind words instead of a critique get no headline and no labels.
    @Test func aReplyWithoutPartsIsOnlyItsWords() async {
        let desk = Desk()
        let trade = desk.trade()
        desk.boss.agree()
        desk.answers = [(200, ##"{"text":"**This matters more.**\n\nTalk to someone."}"##)]
        #expect(await desk.boss.ask(about: trade, words: "x") == nil)
        #expect(
            desk.boss.critique(of: trade)?.parts == nil
                && desk.boss.critique(of: trade)?.paragraphs == ["This matters more.", "Talk to someone."]
        )
        desk.reopen()
        #expect(desk.boss.critique(of: trade)?.paragraphs.count == 2)
    }

    @Test func aHelpPageOpensWithItsFirstSentence() {
        func split(_ text: String) -> [String?] {
            let words = PitBoss.Critique(words: "x", text: text, answeredAt: .now).openingAndRest
            return [words.opening, words.rest]
        }
        #expect(
            split("This matters more. You aren’t alone.\n\nTalk to someone.")
                == ["This matters more.", "You aren’t alone.\n\nTalk to someone."]
        )
        #expect(split("You lost $1.5k today! Rest.") == ["You lost $1.5k today!", "Rest."])
        #expect(split("Rest now") == ["Rest now", ""])
        #expect(split("Please rest\nTalk to someone.") == ["Please rest", "Talk to someone."])
        let long = String(repeating: "on and ", count: 20) + "on. Rest."
        #expect(split(long) == [nil, long])
    }
}

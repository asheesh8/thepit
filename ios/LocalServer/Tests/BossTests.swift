import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import ThePit

/// Pit Boss against a stand-in server: what is asked, when, and what is kept.
@MainActor @Suite(.serialized) struct BossTests {
    @MainActor final class Desk {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let ledger: Ledger, sync: Sync
        var boss: PitBoss
        var asked: [[String: String]] = [], tokens: [String] = []
        /// What the server says next, in order. The last one repeats.
        var answers: [(Int, String)] = [(200, #"{"text":"You chased it.\n\nYou know better.\n\nWait.","parts":{"verdict":"You chased it.","happened":"You know better.","next":"Wait."}}"#)]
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
            let file = folder.appending(path: "account.json"), user = UUID()
            if signedIn { try! JSONEncoder().encode(Sync.Known(user: user, email: "a@example.com")).write(to: file) }
            let session = Server.Session(user: user, email: "a@example.com", access: "old", refresh: "r", until: .distantFuture)
            sync = Sync(server: server, file: file, secrets: Secrets(read: { session }, save: { _ in true }),
                        store: Store(defaults: UserDefaults(suiteName: folder.lastPathComponent)!), ledger: opened)
            book = opened
            boss = PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: opened)
            box.desk = self
        }
        let book: Ledger

        func reopen() { boss = PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: book) }

        private func answer(_ request: URLRequest) async throws -> (Data, Int) {
            if down { throw URLError(.notConnectedToInternet) }
            if request.url!.path.hasSuffix("token") {
                return (Data(#"{"access_token":"new","refresh_token":"r2","expires_in":3600,"user":{"id":"\#(UUID().uuidString)"}}"#.utf8), 200)
            }
            #expect(request.url!.path == "/functions/v1/pit-boss" && request.value(forHTTPHeaderField: "apikey") == "public")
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
        let desk = Desk(), trade = desk.trade()
        #expect(await desk.boss.ask(trade, words: "I lost $100.") == .broken)
        #expect(desk.asked.isEmpty)
        desk.boss.agree()
        #expect(await desk.boss.ask(trade, words: "I lost $100.") == nil)
        // The words on the page and what kind of thing it is. Nothing else.
        #expect(desk.asked == [["about": "trade", "words": "I lost $100."]])
        let critique = desk.boss.critique(trade)
        #expect(critique?.words == "I lost $100." && critique?.parts?.verdict == "You chased it.")
        // Nothing to praise, so there is no line about it.
        #expect(critique?.parts?.labeled.map(\.label) == ["What happened", "One thing for next time"])
        desk.reopen()
        #expect(desk.boss.agreed && desk.boss.critique(trade) == critique && desk.asked.count == 1)
    }

    @Test func troubleIsSaidPlainly() async {
        let desk = Desk(), trade = desk.trade()
        desk.boss.agree()
        for (status, body, trouble) in [(429, "{}", PitBoss.Trouble.enough), (502, "{}", .broken), (400, "{}", .broken), (200, "{}", .broken), (200, #"{"text":"  "}"#, .broken),
                                       (200, #"{"text":"x","parts":{"verdict":"Half."}}"#, .broken)] {
            desk.answers = [(status, body)]
            #expect(await desk.boss.ask(trade, words: "x") == trouble)
            #expect(desk.boss.critique(trade) == nil && desk.boss.reading == nil)
        }
        desk.down = true
        #expect(await desk.boss.ask(trade, words: "x") == .offline)
        let before = desk.asked.count
        #expect(await desk.boss.ask(trade, words: String(repeating: "x", count: PitBoss.limit + 1)) == .broken)
        #expect(desk.asked.count == before)
        let out = Desk(signedIn: false), other = out.trade()
        out.boss.agree()
        #expect(await out.boss.ask(other, words: "x") == .signedOut && out.asked.isEmpty)
    }

    @Test func anOldSignInIsRenewedOnce() async {
        let desk = Desk(), trade = desk.trade()
        desk.boss.agree()
        desk.answers = [(401, "{}"), (200, #"{"text":"Fine."}"#)]
        #expect(await desk.boss.ask(trade, words: "x") == nil)
        #expect(desk.tokens == ["Bearer old", "Bearer new"])
    }

    @Test func anAnswerGoesWithItsTrade() async {
        let desk = Desk(), trade = desk.trade(), day = PitBoss.Subject.day(TradingDay())
        desk.boss.agree()
        _ = await desk.boss.ask(trade, words: "x"); _ = await desk.boss.ask(day, words: "y")
        #expect(desk.boss.critiques.count == 2 && desk.asked.last?["about"] == "day")
        desk.book.change { $0.trades = [] }; desk.boss.tidy()
        #expect(desk.boss.critiques.isEmpty)
        // Removed while it was being read.
        let second = desk.trade()
        desk.during = { desk.book.change { $0.trades = [] } }
        #expect(await desk.boss.ask(second, words: "x") == nil)
        #expect(desk.boss.critiques.isEmpty)
    }

    @Test func deletingWhileItReadsKeepsNothing() async {
        let desk = Desk(), trade = desk.trade()
        desk.boss.agree()
        desk.during = {
            // One at a time.
            #expect(await desk.boss.ask(trade, words: "x") == .broken)
            desk.boss.erase()
        }
        #expect(await desk.boss.ask(trade, words: "x") == nil)
        #expect(desk.asked.count == 1 && !desk.boss.agreed && desk.boss.critiques.isEmpty && desk.boss.reading == nil)
        desk.reopen()
        #expect(!desk.boss.agreed && desk.boss.critiques.isEmpty)
    }

    /// Kind words instead of a critique get no headline and no labels.
    @Test func aReplyWithoutPartsIsOnlyItsWords() async {
        let desk = Desk(), trade = desk.trade()
        desk.boss.agree()
        desk.answers = [(200, ##"{"text":"**This matters more.**\n\nTalk to someone."}"##)]
        #expect(await desk.boss.ask(trade, words: "x") == nil)
        #expect(desk.boss.critique(trade)?.parts == nil && desk.boss.critique(trade)?.paragraphs == ["This matters more.", "Talk to someone."])
        desk.reopen()
        #expect(desk.boss.critique(trade)?.paragraphs.count == 2)
    }
}

import XCTest
@testable import ThePit

@MainActor final class PitBossTests: XCTestCase {
    private var day: TradingDay { TradingDay() }

    private func pit(_ trades: [Trade], close: Bool = false) -> Pit {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let
            store = CheckInStore(
                file: folder.appending(path: "check-ins.json"),
                defaults: UserDefaults(suiteName: folder.lastPathComponent)!
            ), ledger = Ledger(file: folder.appending(path: "ledger.json"))
        var c = CheckIn(day: day)
        c.sleep = .under5
        c.mood = .angry
        c.push = .money
        c.argument = .notRight
        c.keptGoing = true
        c.body = .drinking
        c.keptGoingAfterBody = true
        c.habit = .gym
        c.habitAnswer = .done
        c.account = Account(name: "Topstep 50K Combine", room: 700)
        c.stop = .init(loss: 300, trades: 3)
        c.setup = .sweep
        c.level = .asiaHigh
        c.promise = .walkAway
        c.signedAt = .now
        store.sign(c)
        let account = PropAccount(name: "Topstep 50K Combine", start: 50_000, maxLoss: 2_000, rule: .fixed)
        ledger.change { book in
            book.accounts = [account]
            book.trades = trades.map {
                var trade = $0
                trade.account = account.id
                return trade
            }
            if close {
                book.closings = [
                    Closing(
                        day: day,
                        traded: !trades.isEmpty,
                        kept: .kept,
                        hit: .hard,
                        note: "wait for it",
                        logged: .tooMany
                    )
                ]
            }
        }
        let sync = Sync(server: nil, secrets: Secrets(read: { nil }, save: { _ in true }), store: store, ledger: ledger)
        return Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: Playbook(file: folder.appending(path: "playbook.json")),
            floor: Floor(service: nil),
            boss: PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: ledger)
        )
    }

    /// The page promises these never leave the phone.
    private func assertPrivate(_ words: String, line: UInt = #line) {
        for word in [
            "slept", "under 5", "angry", "need the money", "argued", "drinking", "gym", "hit me", "Topstep", "700",
            "50,000",
        ] {
            XCTAssertFalse(words.localizedCaseInsensitiveContains(word), "\(word) in: \(words)", line: line)
        }
    }

    func testATradeReadsThePlanTheTradeAndNothingPrivate() {
        let first = Trade(result: -50, market: "ES", handled: .leftAlone)
        let second = Trade(
            result: -100,
            side: .short,
            market: "MNQ",
            inPlan: false,
            tag: .chased,
            want: .nextSetup,
            note: "too early"
        )
        let words = pit([first, second]).wordsForPitBoss(about: .trade(second.id)).spoken
        XCTAssertTrue(
            words.hasPrefix(
                "I said I’d wait for a sweep of Asia high, then a 5-minute entry. I’d stop at $300 or 3 trades. If I lost two in a row, I’d walk away for 15 minutes. I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup. My note: too early. The trade before it lost $50. I logged it at "
            ),
            words
        )
        XCTAssertTrue(words.hasSuffix("trade 2 of 2 that day."), words)
        assertPrivate(words)
        XCTAssertTrue(pit([]).wordsForPitBoss(about: .trade(UUID())).isEmpty)
    }

    func testAClosedDayReadsItsTradesAndTheClose() {
        let words = pit([Trade(result: 80, market: "ES", handled: .leftAlone)], close: true).wordsForPitBoss(
            about: .day(day)
        ).spoken
        XCTAssertTrue(
            words.contains(
                "I traded once. I made $80 long ES. It was in my plan. Once in, I left it alone. At the close, I said I kept my limits, but took too many trades. Next time, wait for it."
            ),
            words
        )
        assertPrivate(words)
        XCTAssertTrue(
            pit([], close: true).wordsForPitBoss(about: .day(day)).spoken.contains("I didn’t trade. Next time")
                || pit([], close: true).wordsForPitBoss(about: .day(day)).spoken.contains("I didn’t trade.")
        )
        // An open day can't be asked about.
        XCTAssertTrue(pit([Trade(result: 80, market: "ES")]).wordsForPitBoss(about: .day(day)).isEmpty)
    }

    func testAVeryLongDayIsCutAndSaysSo() {
        let trades = (0..<40).map { _ in
            Trade(result: -10, market: "MNQ", inPlan: false, tag: .chased, note: String(repeating: "why ", count: 40))
        }
        let words = pit(trades, close: true).wordsForPitBoss(about: .day(day)).spoken
        XCTAssertLessThanOrEqual(words.utf16.count, PitBoss.characterLimit)
        XCTAssertTrue(words.contains("After that I took"), words)
        XCTAssertTrue(words.contains("more trades, for −$"), words)
    }
}

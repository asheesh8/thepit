import XCTest

@testable import ThePit

/// Screens change saved data only through a named action. Each one is checked here, without a screen.
@MainActor final class StoreActionsTests: XCTestCase {
    private let today = TradingDay()
    private var ledger: Ledger!

    override func setUp() async throws {
        ledger = Ledger(file: nil)
    }

    private func account(_ name: String, balance: Int = 50_000) -> PropAccount {
        PropAccount(name: name, start: 50_000, maxLoss: 2_000, rule: .fixed, balance: balance)
    }

    // MARK: The walk and the week

    func testEndingTheWalkTakesItAway() async {
        ledger.change { book in
            book.hold = Hold(
                day: self.today,
                promise: .walkAway,
                reason: .twoLosses,
                signed: true,
                until: .distantFuture
            )
        }
        ledger.endHold()
        XCTAssertNil(ledger.book.hold)
    }

    func testAWeekHasOneNote() async {
        let lastWeek = WeekNote(
            week: TradingDay(Clock.now.addingTimeInterval(-7 * 24 * 60 * 60)),
            change: "Wait for the close"
        )
        ledger.keep(lastWeek)
        ledger.keep(WeekNote(week: today, change: "Trade less"))
        ledger.keep(WeekNote(week: today, change: "Stop at noon"))
        XCTAssertEqual(ledger.book.weeks, [lastWeek, WeekNote(week: today, change: "Stop at noon")])
    }

    // MARK: Trades and strategies

    func testLinkingATradeLeavesTheOthersAlone() async {
        let first = Trade(day: today, result: 100, side: .long, market: "NQ")
        let second = Trade(day: today, result: -50, side: .short, market: "NQ")
        ledger.change { $0.trades = [first, second] }
        let strategy = UUID()

        ledger.link(first.id, to: strategy)
        XCTAssertEqual(ledger.book.trades.map(\.strategy), [strategy, nil])

        ledger.link(first.id, to: nil)
        XCTAssertEqual(ledger.book.trades.map(\.strategy), [nil, nil])
    }

    // MARK: Accounts

    func testASecondAccountWithTheSameNameGetsANumber() async {
        XCTAssertEqual(ledger.freeName(like: "Apex 50K"), "Apex 50K")
        ledger.add(account("Apex 50K"))
        XCTAssertEqual(ledger.freeName(like: "Apex 50K"), "Apex 50K #2")
        ledger.add(account("Apex 50K #2"))
        XCTAssertEqual(ledger.freeName(like: "Apex 50K"), "Apex 50K #3")
    }

    /// The check-in said this account had $50,000 this morning, so $300 less now was lost today.
    func testADropSinceTheCheckInWasLostToday() async throws {
        let apex = account("Apex 50K")
        ledger.add(apex)
        var checkIn = CheckIn(day: today)
        checkIn.account = Account(name: "Apex 50K", room: 2_000)
        checkIn.signedAt = Clock.now

        ledger.type(balance: 49_700, for: apex.id, closed: false, checkIn: checkIn)
        let saved = try XCTUnwrap(ledger.account(apex.id))
        XCTAssertEqual(saved.balance, 49_700)
        XCTAssertEqual(saved.unlogged, -300)
    }

    /// Nothing said what it had this morning, so the old balance may be from last week.
    func testADropWithNothingToCompareToIsNotTodays() async throws {
        let apex = account("Apex 50K")
        ledger.add(apex)
        ledger.type(balance: 49_700, for: apex.id, closed: false, checkIn: CheckIn(day: today))
        let saved = try XCTUnwrap(ledger.account(apex.id))
        XCTAssertEqual(saved.balance, 49_700)
        XCTAssertNil(saved.unlogged)
    }

    /// A trade can be logged before checking in. Without my signature the day has no number to count a drop from.
    func testADropBeforeCheckingInIsNotTodaysEvenAfterATrade() async throws {
        let apex = account("Apex 50K")
        ledger.add(apex)
        ledger.change { $0.trades = [Trade(day: self.today, result: -100, account: apex.id)] }
        ledger.type(balance: 49_700, for: apex.id, closed: false, checkIn: CheckIn(day: today))
        XCTAssertNil(try XCTUnwrap(ledger.account(apex.id)).unlogged)
    }

    /// I signed for one account and traded another, so that trade says what the other one had.
    func testADropOnAnotherAccountCountsOnceItWasTradedToday() async throws {
        let apex = account("Apex 50K")
        ledger.add(apex)
        ledger.change { $0.trades = [Trade(day: self.today, result: -100, account: apex.id)] }
        var checkIn = CheckIn(day: today)
        checkIn.account = Account(name: "Topstep 50K", room: 2_000)
        checkIn.signedAt = Clock.now
        ledger.type(balance: 49_700, for: apex.id, closed: false, checkIn: checkIn)
        XCTAssertNotNil(try XCTUnwrap(ledger.account(apex.id)).unlogged)
    }

    // MARK: Write-ups

    func testAWriteUpKeepsItsWordsWhenItIsDoneOrShared() async {
        let playbook = Playbook(file: nil)
        let writeUp = WriteUp(
            strategy: UUID(),
            title: "12 tests",
            body: "It works best after a sweep",
            next: "Test 20 more"
        )
        playbook.put(writeUp)

        playbook.mark(writeUp.id, done: true)
        playbook.share(writeUp.id, true)

        var expected = writeUp
        expected.done = true
        expected.shared = true
        XCTAssertEqual(playbook.book.writeUps, [expected])
    }
}

import XCTest
@testable import ThePit

/// Worked numbers from the firms' own help pages, read January 1, 2027, plus what the app adds around them.
final class LedgerTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private var monday: Date { date("2027-01-04T15:00:00Z") }
    private var tuesday: Date { date("2027-01-05T15:00:00Z") }
    private func plan(_ name: String) -> Plan { Plan.all.first { $0.name == name }! }

    private func account(_ rule: LimitRule, lock: Int? = nil, balance: Int = 50_000, highest: Int? = nil) -> PropAccount {
        PropAccount(name: "A", start: 50_000, maxLoss: 2_000, rule: rule, lock: lock, balance: balance, highest: highest, now: monday)
    }

    // MARK: The limit

    /// Topstep's example: $500 up lifts the limit to $48,500, and $500 down leaves it there.
    func testTopstepCombineFollowsTheClose() {
        var a = account(.highestClose, lock: 50_000)
        XCTAssertEqual(a.limit, 48_000)
        a.type(balance: 50_500, closed: true, now: monday)
        XCTAssertEqual(a.limit, 48_500)
        a.type(balance: 50_000, closed: true, now: tuesday)
        XCTAssertEqual(a.limit, 48_500)
        XCTAssertEqual(a.room(on: TradingDay(tuesday)), 1_500)
    }

    /// The research example the old Vault gets wrong: closed at $51,500, now $50,200, so $700 is left.
    func testSevenHundredLeft() {
        XCTAssertEqual(account(.highestClose, lock: 50_000, balance: 50_200, highest: 51_500).room(on: TradingDay(monday)), 700)
    }

    func testTopstepLocksAtTheStart() {
        var a = account(.highestClose, lock: 50_000)
        a.type(balance: 53_000, closed: true, now: monday)
        XCTAssertEqual(a.limit, 50_000)
        XCTAssertTrue(a.isLocked)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 3_000)
    }

    /// Topstep's funded example: starts at $0 with the limit at -$2,000, and locks at $0. A payout puts it at $0.
    func testTopstepExpressFunded() {
        var a = plan("50K Express Funded").account(balance: 0, highest: nil)
        XCTAssertEqual(a.limit, -2_000)
        a.type(balance: 500, closed: true, now: monday)
        XCTAssertEqual(a.limit, -1_500)
        a.paidOut(200)
        XCTAssertEqual(a.limit, 0)
        XCTAssertEqual(a.balance, 300)
        a.type(balance: 2_000, closed: true, now: tuesday)
        XCTAssertEqual(a.limit, 0)
    }

    /// Apex's end-of-day example, step by step.
    func testApexEndOfDay() {
        var a = plan("50K end of day").account(balance: 50_000, highest: nil)
        for (close, limit) in [(50_800, 48_800), (51_600, 49_600), (50_900, 49_600), (52_000, 50_000)] {
            a.type(balance: close, closed: true, now: monday)
            XCTAssertEqual(a.limit, limit)
        }
    }

    /// Apex's intraday example: open profit to $50,900 lifts the limit, and giving it back doesn't lower it.
    func testApexIntraday() {
        var a = plan("50K intraday").account(balance: 50_000, highest: nil)
        a.type(highest: 50_900)
        XCTAssertEqual(a.limit, 48_900)
        a.type(balance: 50_300, closed: false, now: monday)
        XCTAssertEqual(a.limit, 48_900)
    }

    /// Apex funded: the limit stops at the start plus $100.
    func testApexFundedLock() {
        XCTAssertEqual(account(.highestBalance, lock: 50_100, balance: 52_100).limit, 50_100)
        XCTAssertEqual(account(.highestBalance, lock: 50_100, balance: 54_000).limit, 50_100)
    }

    func testStaticNeverMoves() {
        var a = account(.fixed)
        a.type(balance: 52_000, closed: true, now: monday)
        XCTAssertEqual(a.limit, 48_000)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 4_000)
    }

    func testMiddayBalanceDoesNotMoveAClosingLimit() {
        var a = account(.highestClose, lock: 50_000)
        a.type(balance: 51_000, closed: false, now: monday)
        XCTAssertEqual(a.limit, 48_000)
        // Nobody closed the day, so the last balance counts as the close.
        a.roll(to: TradingDay(tuesday))
        XCTAssertEqual(a.limit, 49_000)
    }

    func testUnknownRuleNeverShowsANumber() {
        let a = account(.unknown)
        XCTAssertNil(a.limit)
        XCTAssertNil(a.room(on: TradingDay(monday)))
        XCTAssertEqual(a.used(on: TradingDay(monday)), 1)
    }

    func testATypedRoomLastsOneDay() {
        var a = PropAccount(name: "B", told: 1_250, now: monday)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 1_250)
        a.traded(-200)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 1_050)
        a.roll(to: TradingDay(tuesday))
        XCTAssertNil(a.room(on: TradingDay(tuesday)))
    }

    func testTouchingTheLimitFails() {
        XCTAssertTrue(account(.fixed, balance: 48_000).failed)
        XCTAssertFalse(account(.fixed, balance: 48_001).failed)
    }

    // MARK: The day

    private func signed(_ promise: CheckIn.Promise = .walkAway, loss: Int = 300, trades: Int = 4) -> CheckIn {
        var c = CheckIn(day: TradingDay(monday))
        c.sleep = .sevenPlus; c.account = Account(name: "A", room: 700)
        c.stop = .init(loss: loss, trades: trades); c.setup = .fourHourGap; c.promise = promise; c.signedAt = monday
        return c
    }

    private func trade(_ result: Int, want: Trade.Want? = nil, on ledger: Ledger) -> Trade {
        Trade(at: monday.addingTimeInterval(60), day: TradingDay(monday), result: result, market: "MNQ", account: ledger.book.accounts.first?.id, want: want)
    }

    private func ledger(_ account: PropAccount? = nil) -> Ledger {
        let ledger = Ledger(file: nil)
        ledger.change { $0.accounts = [account ?? self.account(.highestClose, lock: 50_000, balance: 50_200, highest: 51_500)] }
        return ledger
    }

    private func state(_ c: CheckIn, _ l: Ledger) -> DayState { DayState(checkIn: c, ledger: l, day: TradingDay(monday)) }

    func testOneLossThenThePromise() {
        let l = ledger(), c = signed()
        XCTAssertEqual(state(c, l).left, 300)
        l.add(trade(-100, want: .nextSetup, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).left, 200)
        XCTAssertEqual(state(c, l).tradesLeft, 3)
        XCTAssertEqual(state(c, l).page, .open)
        l.add(trade(-100, want: .nextSetup, on: l), promise: c.promise, now: monday)
        guard case .hold(let hold) = state(c, l).page else { return XCTFail("No promise after two losses") }
        XCTAssertEqual(hold.until, monday.addingTimeInterval(900))
        XCTAssertEqual(l.book.accounts[0].balance, 50_000)
    }

    func testWantingTheMoneyBackBringsThePromiseAfterOneLoss() {
        let l = ledger(), c = signed()
        l.add(trade(-100, want: .moneyBack, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(l.book.hold?.reason, .moneyBack)
    }

    func testAWinBreaksTheRowAndNeverRaisesTheStop() {
        let l = ledger(), c = signed()
        l.add(trade(-50, on: l), promise: c.promise, now: monday)
        l.add(trade(400, on: l), promise: c.promise, now: monday)
        l.add(trade(-50, on: l), promise: c.promise, now: monday)
        XCTAssertNil(l.book.hold)
        XCTAssertEqual(state(c, l).left, 300)
    }

    func testStops() {
        let l = ledger(), c = signed(loss: 200)
        l.add(trade(-200, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.loss))
        let m = ledger(), d = signed(trades: 1)
        m.add(trade(50, on: m), promise: d.promise, now: monday)
        XCTAssertEqual(state(d, m).page, .stopped(.trades))
        let n = ledger(), e = signed(.stopForDay)
        for _ in 0..<2 { n.add(trade(-10, on: n), promise: e.promise, now: monday) }
        XCTAssertEqual(state(e, n).page, .stopped(.chose))
    }

    func testTradingAfterSigningNoTradeStops() {
        let l = ledger()
        var c = signed(); c.setup = CheckIn.Setup.none; c.level = nil; c.promise = nil; c.stop = nil; c.account = nil
        XCTAssertEqual(state(c, l).page, .notTrading)
        l.add(trade(-10, on: l), promise: nil, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.noTrade))
    }

    func testTheNumberIsNeverMoreThanTheAccountHasOrTheMorningAllowed() {
        let l = ledger(account(.fixed, balance: 48_250)), c = signed()
        XCTAssertEqual(state(c, l).left, 250, "A $300 stop with $250 of room")
        l.add(trade(200, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).left, 300, "The win made room in the account, and the signed stop still holds")
    }

    func testHowLongTheyStayedAway() {
        let l = ledger()
        func add(_ result: Int, _ minute: Double) {
            var t = trade(result, on: l); t.at = monday.addingTimeInterval(minute * 60)
            l.add(t, promise: .walkAway, now: t.at)
        }
        add(-10, 0); add(20, 1); add(-10, 2); add(-10, 5)
        XCTAssertNil(l.minutesAway(on: TradingDay(monday)))
        add(-10, 11)
        XCTAssertEqual(l.minutesAway(on: TradingDay(monday)), 6)
    }

    func testTheNearestLimitWins() {
        let small = ledger(account(.fixed, balance: 48_120)), c = signed()
        XCTAssertEqual(state(c, small).left, 120)
        XCTAssertEqual(state(c, small).nearest, .account)
        var firm = account(.fixed); firm.dailyLoss = 250
        XCTAssertEqual(state(c, ledger(firm)).left, 250)
        XCTAssertEqual(state(c, ledger(firm)).nearest, .daily)
    }

    func testRemovingATradePutsTheBalanceBackUnlessItWasTypedSince() {
        let l = ledger(), t = trade(-100, on: l)
        l.add(t, promise: nil, now: monday)
        l.remove(t)
        XCTAssertEqual(l.book.accounts[0].balance, 50_200)
        l.add(t, promise: nil, now: monday)
        l.update(l.book.accounts[0].id) { $0.type(balance: 50_150, closed: true, now: tuesday) }
        l.remove(t)
        XCTAssertEqual(l.book.accounts[0].balance, 50_150)
    }

    func testTheCheckInAndAccountsAgree() {
        let l = ledger()
        l.take(Account(name: "A", room: 500), now: monday)
        XCTAssertEqual(l.book.accounts[0].room(on: TradingDay(monday)), 500)
        XCTAssertEqual(l.book.accounts[0].limit, 49_500)
        l.take(Account(name: "New", room: 900), now: monday)
        XCTAssertEqual(l.rooms(on: TradingDay(monday), last: "New").map(\.name), ["New", "A"])
    }

    // MARK: Patterns

    private func history(_ count: Int, short: Set<Int>, broke: Set<Int>) -> ([CheckIn], [Closing], TradingDay) {
        var day = TradingDay(monday), checkIns: [CheckIn] = [], closings: [Closing] = []
        for i in 0..<count {
            var c = CheckIn(day: day); c.sleep = short.contains(i) ? .under5 : .sevenPlus; c.signedAt = monday
            checkIns.insert(c, at: 0)
            closings.insert(Closing(day: day, traded: true, kept: broke.contains(i) ? .tooMany : .kept), at: 0)
            day = day.previous
        }
        return (checkIns, closings, TradingDay(monday))
    }

    func testPatternsWaitForTenDaysAndCountBothSides() {
        let few = history(9, short: [0, 1, 2, 3], broke: [0, 1, 2])
        XCTAssertTrue(Pattern.find(few.0, few.1).isEmpty)
        let enough = history(14, short: [0, 1, 2, 3, 4], broke: [0, 1, 2, 9])
        let found = Pattern.find(enough.0, enough.1)
        XCTAssertEqual(found.map(\.id), ["sleep"])
        XCTAssertEqual([found[0].broke, found[0].days, found[0].otherBroke, found[0].otherDays], [3, 5, 1, 9])
    }

    func testFourShortNightsSayWhatIsMissing() {
        let days = history(12, short: [0, 1, 2, 3], broke: [0, 1, 2, 3])
        XCTAssertTrue(Pattern.find(days.0, days.1).isEmpty)
        XCTAssertEqual(Pattern.missing(days.0, days.1), "1 more short night and I can compare sleep.")
    }

    func testStreakSkipsWeekends() {
        let days = history(7, short: [], broke: [0, 1, 2])
        XCTAssertEqual(Pattern.streak(days.0, days.1, today: days.2), 7)
        XCTAssertEqual(Pattern.streak(days.0, days.1, today: TradingDay(tuesday)), 7)
    }

    // MARK: Keeping it

    func testSavesReadsBackAndNeverWritesOverWhatItCannotRead() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), file = folder.appending(path: "ledger.json")
        let first = Ledger(file: file)
        first.change { $0.accounts = [self.account(.fixed)]; $0.trades = [Trade(result: -5, market: "MNQ")] }
        XCTAssertFalse(first.saveFailed)
        XCTAssertEqual(Ledger(file: file).book, first.book)

        try Data("not a ledger".utf8).write(to: file)
        let second = Ledger(file: file)
        second.change { $0.doneDay = TradingDay() }
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains("unread") }
        XCTAssertEqual(kept.count, 1)

        second.erase()
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    func testAFailedSaveSaysSo() {
        let ledger = Ledger(file: URL(filePath: "/dev/null/ledger.json"))
        ledger.change { $0.doneDay = TradingDay() }
        XCTAssertTrue(ledger.saveFailed)
        XCTAssertNotNil(ledger.book.doneDay)
    }
}

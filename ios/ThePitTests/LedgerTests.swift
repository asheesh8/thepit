import XCTest

@testable import ThePit

/// Worked numbers from the firms' own help pages, read January 1, 2027, plus what the app adds around them.
@MainActor final class LedgerTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private var monday: Date { date("2027-01-04T15:00:00Z") }
    private var tuesday: Date { date("2027-01-05T15:00:00Z") }
    private func plan(_ name: String) -> Plan { Plan.all.first { $0.name == name }! }

    private func account(_ rule: LimitRule, lock: Int? = nil, balance: Int = 50_000, highest: Int? = nil) -> PropAccount
    {
        PropAccount(
            name: "A",
            start: 50_000,
            maxLoss: 2_000,
            rule: rule,
            lock: lock,
            balance: balance,
            highest: highest,
            now: monday
        )
    }

    // MARK: The limit

    /// Topstep's example: $500 up lifts the limit to $48,500, and $500 down leaves it there.
    func testTopstepCombineFollowsTheClose() async {
        var a = account(.highestClose, lock: 50_000)
        XCTAssertEqual(a.limit, 48_000)
        a.type(balance: 50_500, closed: true, now: monday)
        XCTAssertEqual(a.limit, 48_500)
        a.type(balance: 50_000, closed: true, now: tuesday)
        XCTAssertEqual(a.limit, 48_500)
        XCTAssertEqual(a.room(on: TradingDay(tuesday)), 1_500)
    }

    /// The research example the old Vault gets wrong: closed at $51,500, now $50,200, so $700 is left.
    func testSevenHundredLeft() async {
        XCTAssertEqual(
            account(.highestClose, lock: 50_000, balance: 50_200, highest: 51_500).room(on: TradingDay(monday)),
            700
        )
    }

    func testTopstepLocksAtTheStart() async {
        var a = account(.highestClose, lock: 50_000)
        a.type(balance: 53_000, closed: true, now: monday)
        XCTAssertEqual(a.limit, 50_000)
        XCTAssertTrue(a.isLocked)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 3_000)
    }

    /// Topstep's funded example: starts at $0 with the limit at -$2,000, and locks at $0. A payout puts it at $0.
    func testTopstepExpressFunded() async {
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
    func testApexEndOfDay() async {
        var a = plan("50K end of day").account(balance: 50_000, highest: nil)
        for (close, limit) in [(50_800, 48_800), (51_600, 49_600), (50_900, 49_600), (52_000, 50_000)] {
            a.type(balance: close, closed: true, now: monday)
            XCTAssertEqual(a.limit, limit)
        }
    }

    /// Apex's intraday example: open profit to $50,900 lifts the limit, and giving it back doesn't lower it.
    func testApexIntraday() async {
        var a = plan("50K intraday").account(balance: 50_000, highest: nil)
        a.type(highest: 50_900)
        XCTAssertEqual(a.limit, 48_900)
        a.type(balance: 50_300, closed: false, now: monday)
        XCTAssertEqual(a.limit, 48_900)
    }

    /// Apex funded: the limit stops at the start plus $100.
    func testApexFundedLock() async {
        XCTAssertEqual(account(.highestBalance, lock: 50_100, balance: 52_100).limit, 50_100)
        XCTAssertEqual(account(.highestBalance, lock: 50_100, balance: 54_000).limit, 50_100)
    }

    func testStaticNeverMoves() async {
        var a = account(.fixed)
        a.type(balance: 52_000, closed: true, now: monday)
        XCTAssertEqual(a.limit, 48_000)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 4_000)
    }

    func testMiddayBalanceDoesNotMoveAClosingLimit() async {
        var a = account(.highestClose, lock: 50_000)
        a.type(balance: 51_000, closed: false, now: monday)
        XCTAssertEqual(a.limit, 48_000)
        // Nobody closed the day, so the last balance counts as the close.
        a.roll(to: TradingDay(tuesday))
        XCTAssertEqual(a.limit, 49_000)
    }

    func testUnknownRuleNeverShowsANumber() async {
        let a = account(.unknown)
        XCTAssertNil(a.limit)
        XCTAssertNil(a.room(on: TradingDay(monday)))
        XCTAssertEqual(a.used(on: TradingDay(monday)), 1)
    }

    func testATypedRoomLastsOneDay() async {
        var a = PropAccount(name: "B", told: 1_250, now: monday)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 1_250)
        a.traded(-200)
        XCTAssertEqual(a.room(on: TradingDay(monday)), 1_050)
        a.roll(to: TradingDay(tuesday))
        XCTAssertNil(a.room(on: TradingDay(tuesday)))
    }

    func testTouchingTheLimitFails() async {
        XCTAssertTrue(account(.fixed, balance: 48_000).failed)
        XCTAssertFalse(account(.fixed, balance: 48_001).failed)
    }

    // MARK: The day

    private func signed(_ promise: CheckIn.Promise = .walkAway, loss: Int = 300, trades: Int = 4) -> CheckIn {
        var c = CheckIn(day: TradingDay(monday))
        c.sleep = .sevenPlus
        c.account = Account(name: "A", room: 700)
        c.stop = .init(loss: loss, trades: trades)
        c.setup = .fourHourGap
        c.promise = promise
        c.signedAt = monday
        return c
    }

    private func trade(_ result: Int, want: Trade.Want? = nil, on ledger: Ledger) -> Trade {
        Trade(
            at: monday.addingTimeInterval(60),
            day: TradingDay(monday),
            result: result,
            market: "MNQ",
            account: ledger.book.accounts.first?.id,
            want: want
        )
    }

    private func ledger(_ account: PropAccount? = nil) -> Ledger {
        let ledger = Ledger(file: nil)
        ledger.change {
            $0.accounts = [account ?? self.account(.highestClose, lock: 50_000, balance: 50_200, highest: 51_500)]
        }
        return ledger
    }

    private func state(_ c: CheckIn, _ l: Ledger) -> DayState {
        DayState(checkIn: c, book: l.book, day: TradingDay(monday))
    }

    func testOneLossThenThePromise() async {
        let l = ledger()
        let c = signed()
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

    func testWantingTheMoneyBackBringsThePromiseAfterOneLoss() async {
        let l = ledger()
        let c = signed()
        l.add(trade(-100, want: .moneyBack, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(l.book.hold?.reason, .moneyBack)
    }

    func testAWinBreaksTheRowAndNeverRaisesTheStop() async {
        let l = ledger()
        let c = signed()
        l.add(trade(-50, on: l), promise: c.promise, now: monday)
        l.add(trade(400, on: l), promise: c.promise, now: monday)
        l.add(trade(-50, on: l), promise: c.promise, now: monday)
        XCTAssertNil(l.book.hold)
        XCTAssertEqual(state(c, l).left, 300)
    }

    func testStops() async {
        let l = ledger()
        let c = signed(loss: 200)
        l.add(trade(-200, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.loss))
        let m = ledger()
        let d = signed(trades: 1)
        m.add(trade(50, on: m), promise: d.promise, now: monday)
        XCTAssertEqual(state(d, m).page, .stopped(.trades))
        let n = ledger()
        let e = signed(.stopForDay)
        for _ in 0..<2 { n.add(trade(-10, on: n), promise: e.promise, now: monday) }
        XCTAssertEqual(state(e, n).page, .stopped(.promised))
    }

    func testTradingAfterSigningNoTradeStops() async {
        let l = ledger()
        var c = signed()
        c.setup = CheckIn.Setup.none
        c.level = nil
        c.promise = nil
        c.stop = nil
        c.account = nil
        XCTAssertEqual(state(c, l).page, .notTrading)
        l.add(trade(-10, on: l), promise: nil, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.noTrade))
    }

    func testTheNumberIsNeverMoreThanTheAccountHasOrTheMorningAllowed() async {
        let l = ledger(account(.fixed, balance: 48_250))
        let c = signed()
        XCTAssertEqual(state(c, l).left, 250, "A $300 stop with $250 of room")
        l.add(trade(200, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).left, 300, "The win made room in the account, and the signed stop still holds")
    }

    func testHowLongTheyStayedAway() async {
        let l = ledger()
        func add(_ result: Int, _ minute: Double) {
            var t = trade(result, on: l)
            t.at = monday.addingTimeInterval(minute * 60)
            l.add(t, promise: .walkAway, now: t.at)
        }
        add(-10, 0)
        add(20, 1)
        add(-10, 2)
        add(-10, 5)
        XCTAssertNil(l.minutesAway(on: TradingDay(monday)))
        add(-10, 11)
        XCTAssertEqual(l.minutesAway(on: TradingDay(monday)), 6)
    }

    func testTheNearestLimitWins() async {
        let small = ledger(account(.fixed, balance: 48_120))
        let c = signed()
        XCTAssertEqual(state(c, small).left, 120)
        XCTAssertEqual(state(c, small).nearest, .account)
        var firm = account(.fixed)
        firm.dailyLoss = 250
        XCTAssertEqual(state(c, ledger(firm)).left, 250)
        XCTAssertEqual(state(c, ledger(firm)).nearest, .daily)
    }

    func testRemovingATradePutsTheBalanceBackUnlessItWasTypedSince() async {
        let l = ledger()
        let t = trade(-100, on: l)
        l.add(t, promise: nil, now: monday)
        l.remove(t)
        XCTAssertEqual(l.book.accounts[0].balance, 50_200)
        l.add(t, promise: nil, now: monday)
        l.update(l.book.accounts[0].id) { $0.type(balance: 50_150, closed: true, now: tuesday) }
        l.remove(t)
        XCTAssertEqual(l.book.accounts[0].balance, 50_150)
    }

    func testTheCheckInAndAccountsAgree() async {
        let l = ledger()
        l.useRoomFromCheckIn(Account(name: "A", room: 500), now: monday)
        XCTAssertEqual(l.book.accounts[0].room(on: TradingDay(monday)), 500)
        XCTAssertEqual(l.book.accounts[0].limit, 49_500)
        l.useRoomFromCheckIn(Account(name: "New", room: 900), now: monday)
        XCTAssertEqual(l.rooms(on: TradingDay(monday), last: "New").map(\.name), ["New", "A"])
    }

    // MARK: A bad day

    func testReadingTheCheckInAgainDoesNotEraseLosses() async {
        let l = ledger()
        let c = signed()
        let today = TradingDay(monday)
        l.useRoomFromCheckIn(c.account!, now: monday)
        l.add(trade(-250, on: l), promise: c.promise, now: monday)
        l.useRoomFromCheckIn(c.account!, now: monday)
        XCTAssertEqual(l.book.accounts[0].room(on: today), 450)
        l.useRoomFromCheckIn(Account(name: "A", room: 400), now: monday)
        XCTAssertEqual(l.book.accounts[0].room(on: today), 400, "A new answer still counts")
    }

    func testWinningItBackDoesNotReopenTheDay() async {
        let l = ledger()
        let c = signed()
        l.add(trade(-300, on: l), promise: c.promise, now: monday)
        l.add(trade(250, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.loss))
        XCTAssertEqual(state(c, l).left, 0)
    }

    func testAFailedAccountStaysFailedUntilTheFirmSaysOtherwise() async {
        let l = ledger(account(.fixed, balance: 48_100))
        let c = signed()
        let loss = trade(-100, on: l)
        l.add(loss, promise: c.promise, now: monday)
        l.add(trade(500, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.account))
        l.update(l.book.accounts[0].id) { $0.type(balance: 48_600, closed: false, now: monday) }
        XCTAssertFalse(l.book.accounts[0].failed)
        var told = PropAccount(name: "B", told: 50, now: monday)
        told.traded(-50)
        told.traded(200)
        XCTAssertTrue(told.failed)
    }

    func testAMistypedLossDoesNotFailTheAccount() async {
        let l = ledger(account(.fixed, balance: 48_100))
        let slip = trade(-1_000, on: l)
        l.add(slip, promise: nil, now: monday)
        XCTAssertTrue(l.book.accounts[0].failed)
        l.remove(slip)
        XCTAssertFalse(l.book.accounts[0].failed)
        XCTAssertEqual(l.book.accounts[0].balance, 48_100)
    }

    func testTradingAfterTheCloseOpensTheDayAgain() async {
        let l = ledger()
        let c = signed()
        let today = TradingDay(monday)
        func close() {
            l.close(
                Closing(
                    day: today,
                    traded: true,
                    kept: .kept,
                    note: "stop sooner",
                    stop: c.stop,
                    count: l.trades(on: today).count,
                    logged: Closing.broken(l.trades(on: today), stop: c.stop)
                )
            )
        }
        l.add(trade(-100, on: l), promise: c.promise, now: monday)
        close()
        XCTAssertEqual(state(c, l).page, .closed)
        XCTAssertEqual(l.closing(today)?.keptLimits, true)
        let more = trade(-50, on: l)
        l.add(more, promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.reopened))
        XCTAssertEqual(l.noteForToday(TradingDay(tuesday))?.note, "stop sooner")
        l.remove(more)
        XCTAssertEqual(state(c, l).page, .closed, "It was a mistake, so the close stands")
        l.add(trade(-400, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.loss))
        close()
        XCTAssertEqual(l.closing(today)?.keptLimits, false)
        XCTAssertEqual(l.closing(today)?.result.spoken, "said I kept my limits, but went past my loss.")
        XCTAssertNil(l.book.reopened)
    }

    func testWhatTheLogSaysAboutTheLimits() async {
        let l = ledger()
        let stop = CheckIn.Stop(loss: 300, trades: 2)
        func said(_ results: Int...) -> Closing.Kept? { Closing.broken(results.map { trade($0, on: l) }, stop: stop) }
        XCTAssertNil(said(-100, -200))
        XCTAssertNil(said(-305), "Slippage on the last trade")
        XCTAssertEqual(said(-400), .pastLoss)
        XCTAssertEqual(said(-300, 250), .pastLoss)
        XCTAssertEqual(said(10, 10, 10), .tooMany)
        XCTAssertEqual(Closing.broken([trade(50, on: l)], stop: .init(loss: 0, trades: 0)), .tooMany)
    }

    func testAnotherAccountTradedTodayCounts() async {
        let l = ledger()
        let c = signed()
        var other = PropAccount(name: "B", start: 50_000, maxLoss: 2_000, rule: .fixed, balance: 48_150, now: monday)
        l.change { $0.accounts.append(other) }
        XCTAssertEqual(state(c, l).left, 300, "Not traded today, so it says nothing")
        var t = trade(-100, on: l)
        t.account = other.id
        l.add(t, promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).left, 50)
        XCTAssertEqual(state(c, l).account?.name, "B")
        other = l.book.accounts[1]
        t = trade(-50, on: l)
        t.account = other.id
        l.add(t, promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.account))
    }

    func testStoppingWithoutACheckIn() async {
        let l = ledger()
        let c = CheckIn(day: TradingDay(monday))
        l.add(trade(-100, on: l), promise: nil, now: monday)
        l.change { $0.doneDay = TradingDay(self.monday) }
        XCTAssertEqual(state(c, l).page, .stopped(.chose))
    }

    func testOneLossNeverBringsTheTwoLossPromise() async {
        let l = ledger()
        let c = signed(.stopForDay)
        l.add(trade(-50, want: .moneyBack, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(l.book.hold?.promise, .walkAway)
        let slip = trade(-50, want: .nextSetup, on: l)
        l.add(slip, promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.promised))
        l.remove(slip)
        XCTAssertNil(l.book.hold)
    }

    func testAPromiseThatEndedTheDayIsNotSwappedForAWalk() async {
        let l = ledger()
        let c = signed(.stopForDay, trades: 9)
        let first = trade(10, on: l)
        l.add(first, promise: c.promise, now: monday)
        for _ in 0..<2 { l.add(trade(-20, on: l), promise: c.promise, now: monday) }
        l.add(trade(5, on: l), promise: c.promise, now: monday)
        l.add(trade(-20, want: .moneyBack, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.promised))
        l.remove(first)
        XCTAssertEqual(state(c, l).page, .stopped(.promised), "Removing another trade changes nothing")
    }

    func testTradingAfterChoosingToStopSaysSo() async {
        let l = ledger()
        let c = signed()
        for _ in 0..<2 { l.add(trade(-20, on: l), promise: c.promise, now: monday) }
        l.change {
            $0.hold = nil
            $0.doneDay = TradingDay(self.monday)
            $0.doneCount = 2
        }
        XCTAssertEqual(state(c, l).page, .stopped(.chose))
        l.add(trade(-20, on: l), promise: c.promise, now: monday)
        XCTAssertEqual(state(c, l).page, .stopped(.again))
    }

    func testRemovingAnotherTradeKeepsTheAccountFailed() async {
        let l = ledger(account(.fixed, balance: 48_100))
        let win = trade(10, on: l)
        for t in [win, trade(-120, on: l), trade(300, on: l)] { l.add(t, promise: nil, now: monday) }
        l.remove(win)
        XCTAssertTrue(l.book.accounts[0].failed)
    }

    func testALossThatWasOnlyTypedStillCounts() async {
        let l = ledger()
        let c = signed()
        let id = l.book.accounts[0].id
        func type(_ balance: Int, counts: Bool = true) {
            l.update(id) { $0.type(balance: balance, closed: false, counts: counts, now: monday) }
        }
        type(50_150, counts: false)
        XCTAssertEqual(state(c, l).left, 300, "Before the check-in it says nothing about today")
        l.add(trade(-100, on: l), promise: c.promise, now: monday)
        type(49_950)
        XCTAssertEqual(state(c, l).unlogged, -100)
        XCTAssertEqual(state(c, l).left, 100)
        type(50_050)
        XCTAssertEqual(state(c, l).left, 200, "Typed back up, so only the log counts")
        type(49_800)
        XCTAssertEqual(state(c, l).page, .stopped(.loss))
        l.open(TradingDay(tuesday))
        XCTAssertNil(l.book.accounts[0].unlogged)
    }

    // MARK: Patterns

    private func history(_ count: Int, short: Set<Int>, broke: Set<Int>) -> ([CheckIn], [Closing], TradingDay) {
        var day = TradingDay(monday)
        var checkIns: [CheckIn] = []
        var closings: [Closing] = []
        for i in 0..<count {
            var c = CheckIn(day: day)
            c.sleep = short.contains(i) ? .under5 : .sevenPlus
            c.signedAt = monday
            checkIns.insert(c, at: 0)
            closings.insert(Closing(day: day, traded: true, kept: broke.contains(i) ? .tooMany : .kept), at: 0)
            day = day.previous
        }
        return (checkIns, closings, TradingDay(monday))
    }

    func testPatternsWaitForTenDaysAndCountBothSides() async {
        let few = history(9, short: [0, 1, 2, 3], broke: [0, 1, 2])
        XCTAssertTrue(Pattern.find(few.0, few.1).isEmpty)
        let enough = history(14, short: [0, 1, 2, 3, 4], broke: [0, 1, 2, 9])
        let found = Pattern.find(enough.0, enough.1)
        XCTAssertEqual(found.map(\.id), ["sleep"])
        XCTAssertEqual([found[0].broke, found[0].days, found[0].otherBroke, found[0].otherDays], [3, 5, 1, 9])
    }

    func testFourShortNightsSayWhatIsMissing() async {
        let days = history(12, short: [0, 1, 2, 3], broke: [0, 1, 2, 3])
        XCTAssertTrue(Pattern.find(days.0, days.1).isEmpty)
        XCTAssertEqual(Pattern.missing(days.0, days.1), "1 more short night and I can compare sleep.")
    }

    func testStreakSkipsWeekends() async {
        let days = history(7, short: [], broke: [0, 1, 2])
        XCTAssertEqual(Pattern.streak(days.0, days.1, today: days.2), 7)
        XCTAssertEqual(Pattern.streak(days.0, days.1, today: TradingDay(tuesday)), 7)
    }

    // MARK: Keeping it

    func testSavesReadsBackAndNeverWritesOverWhatItCannotRead() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let file = folder.appending(path: "ledger.json")
        let first = Ledger(file: file)
        first.change {
            $0.accounts = [self.account(.fixed)]
            $0.trades = [Trade(result: -5, market: "MNQ")]
        }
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

    func testAFailedSaveSaysSo() async {
        let ledger = Ledger(file: URL(filePath: "/dev/null/ledger.json"))
        ledger.change { $0.doneDay = TradingDay() }
        XCTAssertTrue(ledger.saveFailed)
        XCTAssertNotNil(ledger.book.doneDay)
    }
}

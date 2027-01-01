import XCTest
@testable import ThePit

/// A trader's bad day, written as what the app should say. A failure here is a finding, not a broken build.
final class BadDayTests: XCTestCase {
    private var day: TradingDay { TradingDay() }

    private func pit(stop: CheckIn.Stop = .init(loss: 300, trades: 5), promise: CheckIn.Promise = .walkAway, signed: Bool = true, accounts: [PropAccount]? = nil) -> Pit {
        let name = "bad-day-\(UUID().uuidString)"
        let store = Store(defaults: UserDefaults(suiteName: name)!), ledger = Ledger(file: nil)
        let all = accounts ?? [PropAccount(name: "Topstep", start: 50_000, maxLoss: 2_000, rule: .highestClose, lock: 50_000, balance: 50_200, highest: 51_500)]
        ledger.change { $0.accounts = all }
        if signed {
            var c = CheckIn(day: day)
            c.sleep = .fiveToSix; c.mood = .tired; c.push = .loss; c.keptGoingAfterLoss = true; c.argument = .no; c.body = .fine
            c.setup = .fourHourGap; c.account = Account(name: all[0].name, room: all[0].room(on: day) ?? 0); c.stop = stop; c.promise = promise
            c.signedAt = Clock.now
            store.sign(c)
        }
        return Pit(store: store, ledger: ledger)
    }

    private func trade(_ pit: Pit, _ result: Int, on account: PropAccount? = nil, want: Trade.Want? = .nextSetup, minutes: Double = 0) {
        let now = Clock.now.addingTimeInterval(minutes * 60)
        pit.ledger.add(Trade(at: now, day: day, result: result, market: "MNQ", account: (account ?? pit.ledger.book.accounts[0]).id, want: result < 0 ? want : nil),
                       promise: pit.checkIn.signedAt == nil ? nil : pit.checkIn.promise, now: now)
    }

    /// Today, tap "Signed 9:31", read it, tap "Start the day".
    func testReadingTheCheckInAgainKeepsTheLoss() {
        let pit = pit()
        pit.leaveCheckIn() // the first "Start the day"
        trade(pit, -100)
        XCTAssertEqual(pit.ledger.book.accounts[0].room(on: day), 600)
        pit.leaveCheckIn()
        XCTAssertEqual(pit.ledger.book.accounts[0].room(on: day), 600, "room after only reading the check-in")
    }

    func testWinningItBackDoesNotReopenTheDay() {
        let pit = pit()
        trade(pit, -300)
        XCTAssertEqual(pit.state.page, .stopped(.loss))
        trade(pit, 250)
        XCTAssertEqual(pit.state.page, .stopped(.loss), "left now says \(pit.state.left)")
    }

    func testAFailedAccountStaysFailed() {
        let pit = pit(stop: .init(loss: 700, trades: 5))
        trade(pit, -700)
        XCTAssertTrue(pit.ledger.book.accounts[0].failed)
        trade(pit, 200)
        XCTAssertTrue(pit.ledger.book.accounts[0].failed, "room now \(pit.ledger.book.accounts[0].room(on: day) ?? -1)")
    }

    func testSwitchingAccountsShowsTheSmallerRoom() {
        let small = PropAccount(name: "Apex", start: 50_000, maxLoss: 2_000, rule: .fixed, balance: 48_150)
        let pit = pit(accounts: [PropAccount(name: "Topstep", start: 50_000, maxLoss: 2_000, rule: .fixed, balance: 50_000), small])
        trade(pit, -100, on: small)
        XCTAssertEqual(pit.ledger.book.accounts[1].room(on: day), 50)
        XCTAssertLessThanOrEqual(pit.state.left, 50, "Today says")
    }

    func testTradingAfterClosingIsSaid() {
        let pit = pit()
        trade(pit, -100)
        pit.ledger.close(Closing(day: day, traded: true, kept: .kept, hit: .little, signedAt: Clock.now))
        trade(pit, -250); trade(pit, -250)
        XCTAssertNotEqual(pit.state.page, .closed, "net \(pit.state.net)")
        XCTAssertFalse(pit.ledger.closing(day)!.keptLimits, "Review counts the day as kept")
    }

    func testDoneWithoutACheckInIsDone() {
        let pit = pit(signed: false)
        trade(pit, -50); trade(pit, -50)
        pit.ledger.change { $0.hold = nil; $0.doneDay = self.day } // what "I’m done for today" does
        XCTAssertEqual(pit.state.page, .stopped(.chose))
    }

    func testOneLossIsNotTwo() {
        let pit = pit(promise: .stopForDay)
        trade(pit, -50, want: .moneyBack)
        XCTAssertEqual(pit.ledger.lossesInARow(on: day), 1)
        XCTAssertNotEqual(pit.state.page, .stopped(.chose), "stopped for two in a row after one loss")
    }

    func testRemovingAWrongLossEndsItsWalk() {
        let pit = pit()
        trade(pit, -50); trade(pit, -50)
        pit.ledger.remove(pit.ledger.book.trades[1])
        XCTAssertNil(pit.ledger.book.hold)
    }

    /// "Tell me its rules" from Today, then Cancel after the second answer.
    func testHalfTypedRulesDoNotAddRoom() {
        let account = PropAccount(name: "Apex 50K", told: 1_250)
        let pit = pit(accounts: [account])
        pit.ledger.update(account.id) { $0.setRule(.highestClose, maxLoss: $0.maxLoss, lock: $0.lock, highest: max($0.mark, $0.balance)) }
        pit.ledger.update(account.id) { $0.maxLoss = 2_000 }
        let room = pit.ledger.book.accounts[0].room(on: day)
        XCTAssertTrue(room == nil || room! <= 1_250, "room is now \(room ?? -1)")
    }

    func testTargetNeedsAStart() {
        var account = PropAccount(name: "Apex 50K", told: 1_250)
        account.setRule(.fixed, maxLoss: 2_000, lock: nil, highest: nil)
        account.type(limit: 48_000); account.type(balance: 49_250, closed: false); account.target = 3_000
        XCTAssertNotEqual(account.toTarget, 0, "says it’s at the target")
    }

    // MARK: Second pass, on 419c614

    /// Two losses ended the day. Trading on, then wanting the money back, must not turn that into a walk.
    func testStoppedForTheDayStaysStopped() {
        let pit = pit(stop: .init(loss: 300, trades: 9), promise: .stopForDay)
        trade(pit, -50); trade(pit, -50)
        XCTAssertEqual(pit.state.page, .stopped(.promised))
        trade(pit, 20)
        XCTAssertEqual(pit.state.page, .stopped(.promised))
        trade(pit, -30, want: .moneyBack)
        XCTAssertEqual(pit.state.page, .stopped(.promised))
    }

    func testRemovingAnotherTradeKeepsTheStop() {
        let pit = pit(stop: .init(loss: 300, trades: 9), promise: .stopForDay)
        trade(pit, 10); trade(pit, -50); trade(pit, -50); trade(pit, 20)
        pit.ledger.remove(pit.ledger.book.trades[0])
        XCTAssertEqual(pit.state.page, .stopped(.promised))
    }

    func testRemovingAnotherTradeKeepsTheAccountFailed() {
        let pit = pit(stop: .init(loss: 700, trades: 9))
        trade(pit, -10, minutes: 1); trade(pit, -700, minutes: 2); trade(pit, 200, minutes: 3)
        pit.ledger.remove(pit.ledger.book.trades[0])
        XCTAssertTrue(pit.ledger.book.accounts[0].failed, "room \(pit.ledger.book.accounts[0].room(on: day) ?? -1)")
    }
}

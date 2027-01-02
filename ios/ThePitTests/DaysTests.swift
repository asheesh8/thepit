import XCTest

@testable import ThePit

/// The month, one day's two columns, and a day's steps.
final class DaysTests: XCTestCase {
    /// 2027-01-13 is a Wednesday. Noon in New York.
    private let wednesday = TradingDay(ISO8601DateFormatter().date(from: "2027-01-13T17:00:00Z")!)

    private func trade(_ result: Int, inPlan: Bool = true, minute: Int = 0) -> Trade {
        Trade(
            at: wednesday.middle.addingTimeInterval(Double(minute) * 60),
            day: wednesday,
            result: result,
            side: .long,
            market: "MNQ",
            inPlan: inPlan,
            tag: inPlan ? nil : .chased
        )
    }

    private func signed() -> CheckIn {
        var checkIn = CheckIn(day: wednesday)
        checkIn.setup = .sweep
        checkIn.level = .asiaHigh
        checkIn.stop = .init(loss: 300, trades: 3)
        checkIn.promise = .walkAway
        return checkIn
    }

    private func closing(_ kept: Closing.Kept?, traded: Bool = true, day: TradingDay? = nil) -> Closing {
        Closing(day: day ?? wednesday, traded: traded, kept: kept)
    }

    // MARK: The month

    func testJanuaryStartsUnderFriday() {
        let january = JournalMonth(of: wednesday, closings: [])
        XCTAssertEqual(january.days.count, 21)
        XCTAssertEqual(january.days.first?.day, 1)
        XCTAssertEqual(january.days.last?.day, 29)
        XCTAssertEqual(january.blanks, 4)
        XCTAssertEqual(january.weeks.map(\.count), [5, 5, 5, 5, 5])
        XCTAssertEqual(january.weeks[0].compactMap { $0 }, [january.days[0]])
        XCTAssertEqual(january.name, "January")
    }

    func testMarksAndCountsOnlyItsOwnDays() {
        let december = wednesday.wholeMonth[0].previous
        let month = JournalMonth(
            of: wednesday,
            closings: [
                closing(.tooMany),
                closing(.kept, day: wednesday.previous),
                closing(nil, traded: false, day: wednesday.next),
                closing(.pastLoss, day: december),
            ]
        )
        XCTAssertEqual(month.closed, 3)
        XCTAssertEqual(month.kept, 2)
        XCTAssertEqual(month.mark(wednesday), .broke)
        XCTAssertEqual(month.mark(wednesday.previous), .kept)
        XCTAssertEqual(month.mark(wednesday.next), .noTrade)
        XCTAssertNil(month.mark(december))
    }

    /// The clocks change on Sunday, March 14, 2027.
    func testAMonthWithAClockChangeKeepsEveryDay() {
        var day = wednesday
        while day.month != 3 { day = day.next }
        XCTAssertEqual(day.wholeMonth.count, 23)
    }

    func testTotals() {
        let totals = TradeTotals([trade(220), trade(-75), trade(0, inPlan: false)])
        XCTAssertEqual([totals.result, totals.won, totals.inPlan, totals.all], [145, 1, 2, 3])
    }

    // MARK: What I said, what I did

    func testABadDayIsRedOnlyWhereItBroke() {
        let trades = [
            trade(-90, inPlan: false), trade(-65, inPlan: false, minute: 4),
            trade(-80, inPlan: false, minute: 10), trade(60, minute: 20),
        ]
        let lines = SaidAndDid.lines(checkIn: signed(), closing: closing(.tooMany), trades: trades, minutesAway: 6)
        XCTAssertEqual(
            lines,
            [
                SaidAndDid(said: "3 trades at most", did: "Took 4", broke: true),
                SaidAndDid(said: "Lose $300 at most", did: "Lost $175"),
                SaidAndDid(said: "Wait for a sweep of Asia high", did: "Waited once", broke: true),
                SaidAndDid(said: "Walk away after two losses", did: "Back in 6 minutes", broke: true),
            ]
        )
    }

    func testAGoodDayHasNoRed() {
        let lines = SaidAndDid.lines(
            checkIn: signed(),
            closing: closing(.kept),
            trades: [trade(220), trade(-75)],
            minutesAway: nil
        )
        XCTAssertEqual(lines.map(\.did), ["Took 2", "Made $145", "Waited every time"])
        XCTAssertFalse(lines.contains(where: \.broke))
    }

    /// Nothing logged shows a moved stop, so my own answer has to.
    func testABrokenLimitTheTradesDoNotShow() {
        let lines = SaidAndDid.lines(
            checkIn: signed(),
            closing: closing(.movedStop),
            trades: [trade(-50)],
            minutesAway: nil
        )
        XCTAssertEqual(lines.last, SaidAndDid(said: "Keep my limits", did: "Moved my stop", broke: true))
    }

    func testPastTheLossIsRedAndStoppingAfterTwoLossesIsNot() {
        let trades = [trade(-200), trade(-200, minute: 5)]
        let lines = SaidAndDid.lines(checkIn: signed(), closing: closing(.pastLoss), trades: trades, minutesAway: nil)
        XCTAssertEqual(lines[1], SaidAndDid(said: "Lose $300 at most", did: "Lost $400", broke: true))
        XCTAssertEqual(lines[3], SaidAndDid(said: "Walk away after two losses", did: "Stopped there"))
    }

    func testADayWithoutACheckInOrATrade() {
        XCTAssertEqual(
            SaidAndDid.lines(checkIn: nil, closing: nil, trades: [trade(-50)], minutesAway: nil),
            [SaidAndDid(said: "No check-in", did: "Took 1, lost $50")]
        )
        var closed = closing(nil, traded: false)
        closed.waited = .never
        let lines = SaidAndDid.lines(checkIn: signed(), closing: closed, trades: [], minutesAway: nil)
        XCTAssertEqual(lines.map(\.did), ["Didn’t log a trade", "It never came"])
    }

    // MARK: Steps

    func testStepsRunFromEvenToTheStop() {
        let day = DaySteps([trade(-90), trade(-65), trade(60)], stop: .init(loss: 300, trades: 3))
        XCTAssertEqual(day.steps.map(\.from), [0, -90, -155])
        XCTAssertEqual(day.steps.map(\.to), [-90, -155, -95])
        XCTAssertEqual(day.place(0), 0)
        XCTAssertEqual(day.place(-300), 1)
        XCTAssertEqual(day.spoken, "−$90, −$65, +$60. I ended at −$95. My stop was $300.")
    }

    func testStepsPastTheStopAndEvenTradesStillFit() {
        XCTAssertEqual(DaySteps([trade(-500)], stop: .init(loss: 300, trades: 3)).place(-500), 1)
        XCTAssertEqual(DaySteps([trade(0)], stop: nil).place(0), 0)
    }

    func testTheStopIsOnlyPastOnceIWentPastIt() {
        let stop = CheckIn.Stop(loss: 300, trades: 3)
        XCTAssertFalse(DaySteps([trade(-100), trade(-200)], stop: stop).wentPastStop)
        XCTAssertFalse(DaySteps([trade(-320)], stop: stop).wentPastStop, "A little past on the last trade is slippage")
        XCTAssertTrue(DaySteps([trade(-370)], stop: stop).wentPastStop)
        XCTAssertTrue(DaySteps([trade(-300), trade(50)], stop: stop).wentPastStop, "I traded again after it")
    }
}

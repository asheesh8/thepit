import XCTest
@testable import ThePit

final class MarketTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func market(_ text: String, _ zone: String = "America/New_York") -> Market {
        Market(day: TradingDay(date(text)), now: date(text), zone: TimeZone(identifier: zone)!)
    }
    /// The time formatter puts a narrow space before AM and PM.
    private func plain(_ text: String?) -> String? { text?.replacingOccurrences(of: "\u{202F}", with: " ") }

    // MARK: Sessions

    func testLondonInWinterAndSummer() {
        XCTAssertEqual(Session.london.next(after: date("2027-01-05T00:00:00Z")).opens, date("2027-01-05T08:00:00Z"))
        XCTAssertEqual(Session.london.next(after: date("2027-07-06T00:00:00Z")).opens, date("2027-07-06T07:00:00Z"))
    }

    /// New York changes its clocks on March 14 and London on March 28. In between, London opens at 4:00 AM in New York.
    func testTheWeeksWhenOnlyOneSideHasChanged() {
        XCTAssertEqual(plain(market("2027-03-12T07:20:00Z").line), "London opens in 40 minutes.")
        XCTAssertEqual(plain(market("2027-03-18T07:20:00Z").line), "London opens in 40 minutes.")
        XCTAssertEqual(Session.newYork.next(after: date("2027-03-12T05:00:00Z")).opens, date("2027-03-12T14:30:00Z"))
        XCTAssertEqual(Session.newYork.next(after: date("2027-03-18T05:00:00Z")).opens, date("2027-03-18T13:30:00Z"))
        let opening = Session.london.next(after: date("2027-03-18T05:00:00Z")).opens
        XCTAssertEqual(plain(market("2027-03-18T07:20:00Z").clock.time(opening)), "4:00 AM")
    }

    func testAsiaBelongsToTheFuturesDayItLeadsInto() {
        let monday = TradingDay(date("2027-01-18T15:00:00Z"))
        let hours = Session.Hours(opens: date("2027-01-18T00:00:00Z"), closes: date("2027-01-18T06:30:00Z"))
        XCTAssertEqual(Session.asia.hours(in: monday), hours)
        XCTAssertEqual(TradingDay(Session.asia.hours(in: monday)!.opens), monday)
    }

    func testHolidaysAndWeekends() {
        // Friday evening in New York: nothing opens until Monday in Tokyo, which is Sunday evening.
        XCTAssertEqual(plain(market("2027-01-15T23:30:00Z").line), "Asia opens Sunday at 7:00 PM.")
        // Martin Luther King Jr. Day: London trades, New York doesn't.
        XCTAssertNil(Session.newYork.hours(in: TradingDay(date("2027-01-18T15:00:00Z"))))
        XCTAssertEqual(plain(market("2027-01-18T15:00:00Z").line), "London is open until 11:30 AM.")
        XCTAssertEqual(Session.newYork.next(after: date("2027-01-18T15:00:00Z")).opens, date("2027-01-19T14:30:00Z"))
        // Easter Monday: New York trades, London doesn't.
        XCTAssertNil(Session.london.hours(in: TradingDay(date("2027-03-29T15:00:00Z"))))
        XCTAssertEqual(plain(market("2027-11-26T16:00:00Z").line), "New York is open until 1:00 PM.")
        for session in Session.allCases {
            _ = session.next(after: date("2027-04-28T20:00:00Z"))
            _ = session.next(after: date("2027-12-24T20:00:00Z"))
        }
    }

    // MARK: News

    func testNewsGoesFirstWhenItIsClose() {
        XCTAssertEqual(plain(market("2027-01-13T12:20:00Z").line), "CPI is at 8:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T13:05:00Z").urgent), "CPI in 25 minutes, at 8:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T13:30:00Z").line), "CPI came out at 8:30 AM.")
        XCTAssertNil(market("2027-01-13T13:45:00Z").urgent)
        XCTAssertEqual(plain(market("2027-01-13T13:45:00Z").line), "New York opens in 45 minutes.")
        XCTAssertEqual(
            plain(market("2027-01-27T19:05:00Z").urgent),
            "The Fed’s news conference in 25 minutes, at 2:30 PM."
        )
    }

    func testTheCheckInOnlySpeaksUpOnABigDay() {
        XCTAssertEqual(plain(market("2027-01-13T12:20:00Z").warning), "CPI is at 8:30 AM. Stops can slip.")
        XCTAssertEqual(plain(market("2027-01-13T02:00:00Z").warning), "CPI is tomorrow at 8:30 AM. Stops can slip.")
        XCTAssertNil(market("2027-01-13T14:00:00Z").warning, "It is already out")
        XCTAssertNil(market("2027-01-15T12:00:00Z").warning, "Retail sales isn’t a big one")
    }

    func testTimesAreOnTheTradersClock() {
        XCTAssertEqual(
            plain(market("2027-01-13T13:05:00Z", "America/Los_Angeles").urgent),
            "CPI in 25 minutes, at 5:30 AM."
        )
    }

    func testReleaseDates() {
        for release in Releases.all {
            XCTAssertFalse(Calendar(identifier: .gregorian).isDateInWeekend(release.at), "\(release)")
        }
        XCTAssertEqual(Releases.all.filter { $0.kind == .fed }.count, 7)
        XCTAssertEqual(Releases.all.filter { $0.kind == .jobs }.map(\.at).first, date("2027-01-08T13:30:00Z"))
        let firstCPIOfSummer = Releases.all.first { $0.kind == .cpi && $0.at > date("2027-07-01T00:00:00Z") }
        XCTAssertEqual(firstCPIOfSummer?.at, date("2027-07-14T12:30:00Z"))
        // PCE and GDP come out together, and the bigger one is first.
        XCTAssertEqual(Releases.on(TradingDay(date("2027-01-28T15:00:00Z"))).map(\.kind), [.pce, .gdp])
    }

    /// Past the end of the lists, the app must not call a day quiet.
    func testItSaysWhenItDoesNotKnow() {
        XCTAssertTrue(Releases.knows(TradingDay(date("2027-12-22T15:00:00Z"))))
        XCTAssertFalse(Releases.knows(TradingDay(date("2027-12-23T15:00:00Z"))))
        XCTAssertFalse(Releases.knows(TradingDay(date("2028-01-10T15:00:00Z"))))
    }

    /// Today's row says something at any hour: the news, then the next session to open or close.
    func testTheRowOnToday() {
        XCTAssertEqual(today("2027-01-15T15:07:00Z"), "No big news today. London closes at 11:30 AM.")
        XCTAssertEqual(today("2027-01-12T07:20:00Z"), "No big news today. London opens in 40 minutes.")
        XCTAssertEqual(today("2027-01-12T09:10:00Z"), "No big news today. New York opens at 9:30 AM.")
        XCTAssertEqual(today("2027-01-12T20:50:00Z"), "No big news today. New York closes at 4:00 PM.")
        XCTAssertEqual(today("2027-01-13T09:00:00Z"), "CPI is at 8:30 AM. New York opens at 9:30 AM.")
        XCTAssertEqual(today("2027-01-13T13:05:00Z"), "CPI in 25 minutes, at 8:30 AM.")
        XCTAssertEqual(today("2027-01-13T17:00:00Z"), "Today’s big news is out. New York closes at 4:00 PM.")
        // It can’t call a day quiet without its dates.
        XCTAssertEqual(today("2028-01-11T17:00:00Z"), "New York closes at 4:00 PM.")
    }

    private func today(_ moment: String) -> String? {
        plain(market(moment).todayInWords)
    }

    func testSessionsInWords() {
        func facts(_ text: String) -> [String?] { Session.allCases.map { plain(market(text).hoursInWords($0)) } }
        XCTAssertEqual(facts("2027-01-15T15:07:00Z"), ["Closed", "to 11:30 AM", "to 4:00 PM"])
        XCTAssertEqual(facts("2027-01-12T07:20:00Z"), ["Closed", "from 3:00 AM", "from 9:30 AM"])
        XCTAssertEqual(facts("2027-01-18T15:07:00Z"), ["Closed", "to 11:30 AM", "Closed"], "Martin Luther King Jr. Day")
        XCTAssertEqual(
            facts("2027-11-26T15:07:00Z"), ["Closed", "to 11:30 AM", "to 1:00 PM"],
            "The day after Thanksgiving"
        )
        XCTAssertEqual(market("2027-01-15T15:07:00Z").day.nameAndDate, "Friday, January 15")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").clock.shortDate(date("2027-01-27T19:00:00Z")), "Jan 27")
    }

    func testTheCountdownWhileASessionIsOpen() {
        let friday = market("2027-01-15T15:07:00Z")
        XCTAssertEqual(friday.clock.timeNow, "10:07")
        XCTAssertEqual(friday.shortCountdown, "1 h 23 min of London left")
        XCTAssertEqual(friday.spokenCountdown, "London is open for 1 hour 23 minutes more.")
        XCTAssertEqual(friday.todaySpoken, "No big news today. London is open for 1 hour 23 minutes more.")
    }

    func testTheCountdownBeforeASessionOpens() {
        let earlyTuesday = market("2027-01-12T07:20:00Z")
        XCTAssertEqual(earlyTuesday.shortCountdown, "London opens in 40 min")
        XCTAssertEqual(earlyTuesday.spokenCountdown, "London opens in 40 minutes.")

        let saturday = market("2027-01-16T17:00:00Z")
        XCTAssertEqual(saturday.shortCountdown, "Asia opens tomorrow")
        XCTAssertEqual(plain(saturday.spokenCountdown), "Asia opens tomorrow at 7:00 PM.")
    }

    func testSessionsStandWhereTheyOpenAndClose() throws {
        let friday = scale("2027-01-15T15:07:00Z")
        XCTAssertEqual(try XCTUnwrap(friday.range(of: .asia)), hours(1)...hours(7.5))
        XCTAssertEqual(try XCTUnwrap(friday.range(of: .london)), hours(9)...hours(17.5))

        let dayAfterThanksgiving = scale("2027-11-26T15:07:00Z")
        XCTAssertEqual(try XCTUnwrap(dayAfterThanksgiving.range(of: .newYork)).upperBound, hours(19))

        let kingDay = scale("2027-01-18T15:07:00Z")
        XCTAssertNil(kingDay.range(of: .newYork))

        let summer = scale("2027-07-14T15:07:00Z")
        XCTAssertEqual(try XCTUnwrap(summer.range(of: .asia)).lowerBound, hours(2))

        // New York has changed its clocks and London hasn't yet.
        let middleOfMarch = scale("2027-03-17T15:07:00Z")
        XCTAssertEqual(try XCTUnwrap(middleOfMarch.range(of: .london)).lowerBound, hours(10))
    }

    /// A session that closed before it opened on the scale would crash the app.
    func testEverySessionOfTheYearFitsOnTheScale() {
        let newYearsDay = date("2027-01-01T17:00:00Z")
        for daysLater in 0..<365 {
            let noon = newYearsDay + Double(daysLater) * 86400
            let scale = FuturesDayScale(day: TradingDay(noon))
            for session in Session.allCases { _ = scale.range(of: session) }
        }
    }

    func testHoursOnTheClockAreTheTradersOwn() {
        XCTAssertEqual(hourLabels(in: "America/New_York"), ["6 PM", "12 AM", "6 AM", "12 PM"])
        XCTAssertEqual(hourLabels(in: "America/Los_Angeles"), ["3 PM", "9 PM", "3 AM", "9 AM"])
        XCTAssertEqual(hourLabels(in: "Asia/Kolkata").first, "4:30 AM")
    }

    /// From Friday 6 PM to Sunday 6 PM the clock shows Monday, and no hand.
    func testTheWeekendHasNoHand() throws {
        XCTAssertEqual(try XCTUnwrap(hand("2027-01-15T15:07:00Z")), hours(16 + 7.0 / 60), accuracy: 0.0001)
        XCTAssertNotNil(hand("2027-01-15T22:30:00Z"))
        XCTAssertNil(hand("2027-01-15T23:30:00Z"))
        XCTAssertNil(hand("2027-01-17T22:30:00Z"))
        XCTAssertEqual(try XCTUnwrap(hand("2027-01-17T23:30:00Z")), hours(0.5), accuracy: 0.0001)
    }

    private func scale(_ moment: String) -> FuturesDayScale {
        FuturesDayScale(day: TradingDay(date(moment)))
    }

    private func hand(_ moment: String) -> Double? {
        scale(moment).positionOfNow(date(moment))
    }

    /// Hours after 6 PM in New York, as a part of the day.
    private func hours(_ count: Double) -> Double { count / 24 }

    private func hourLabels(in zone: String) -> [String?] {
        let friday = market("2027-01-15T15:07:00Z", zone)
        return FuturesDayScale(day: friday.day).quarters.map { plain(friday.clock.hour($0)) }
    }

    func testTheNextBigDayHasAllOfIt() {
        let now = date("2027-01-15T15:07:00Z")
        let next = Releases.nextBigDay(after: TradingDay(now), now: now)
        XCTAssertEqual(next.map(\.kind), [.fed, .fedTalk])
        XCTAssertEqual(
            plain(market("2027-01-15T15:07:00Z").describeNextBigOne(next)),
            "The next big one. 2:00 PM, then the Fed’s news conference at 2:30 PM."
        )
        XCTAssertEqual(next.map(\.at), [date("2027-01-27T19:00:00Z"), date("2027-01-27T19:30:00Z")])
    }
}

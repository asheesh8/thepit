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
        XCTAssertEqual(market("2027-03-18T07:20:00Z").time(Session.london.next(after: date("2027-03-18T05:00:00Z")).opens).prefix(4), "4:00")
    }

    func testAsiaBelongsToTheFuturesDayItLeadsInto() {
        let monday = TradingDay(date("2027-01-18T15:00:00Z"))
        XCTAssertEqual(Session.asia.hours(in: monday), .init(opens: date("2027-01-18T00:00:00Z"), closes: date("2027-01-18T06:30:00Z")))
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
        for session in Session.allCases { _ = session.next(after: date("2027-04-28T20:00:00Z")); _ = session.next(after: date("2027-12-24T20:00:00Z")) }
    }

    // MARK: News

    func testNewsGoesFirstWhenItIsClose() {
        XCTAssertEqual(plain(market("2027-01-13T12:20:00Z").line), "CPI is at 8:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T13:05:00Z").urgent), "CPI in 25 minutes, at 8:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T13:30:00Z").line), "CPI came out at 8:30 AM.")
        XCTAssertNil(market("2027-01-13T13:45:00Z").urgent)
        XCTAssertEqual(plain(market("2027-01-13T13:45:00Z").line), "New York opens in 45 minutes.")
        XCTAssertEqual(plain(market("2027-01-27T19:05:00Z").urgent), "The Fed’s news conference in 25 minutes, at 2:30 PM.")
    }

    func testTheCheckInOnlySpeaksUpOnABigDay() {
        XCTAssertEqual(plain(market("2027-01-13T12:20:00Z").warning), "CPI is at 8:30 AM. Stops can slip.")
        XCTAssertEqual(plain(market("2027-01-13T02:00:00Z").warning), "CPI is tomorrow at 8:30 AM. Stops can slip.")
        XCTAssertNil(market("2027-01-13T14:00:00Z").warning, "It is already out")
        XCTAssertNil(market("2027-01-15T12:00:00Z").warning, "Retail sales isn’t a big one")
    }

    func testTimesAreOnTheTradersClock() {
        XCTAssertEqual(plain(market("2027-01-13T13:05:00Z", "America/Los_Angeles").urgent), "CPI in 25 minutes, at 5:30 AM.")
    }

    func testReleaseDates() {
        for release in Releases.all { XCTAssertFalse(Calendar(identifier: .gregorian).isDateInWeekend(release.at), "\(release)") }
        XCTAssertEqual(Releases.all.filter { $0.kind == .fed }.count, 7)
        XCTAssertEqual(Releases.all.filter { $0.kind == .jobs }.map(\.at).first, date("2027-01-08T13:30:00Z"))
        XCTAssertEqual(Releases.all.first { $0.kind == .cpi && $0.at > date("2027-07-01T00:00:00Z") }?.at, date("2027-07-14T12:30:00Z"))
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
        XCTAssertEqual(plain(market("2027-01-15T15:07:00Z").row), "No big news today. London closes at 11:30 AM.")
        XCTAssertEqual(plain(market("2027-01-12T07:20:00Z").row), "No big news today. London opens in 40 minutes.")
        XCTAssertEqual(plain(market("2027-01-12T09:10:00Z").row), "No big news today. New York opens at 9:30 AM.")
        XCTAssertEqual(plain(market("2027-01-12T20:50:00Z").row), "No big news today. New York closes at 4:00 PM.")
        XCTAssertEqual(plain(market("2027-01-13T09:00:00Z").row), "CPI is at 8:30 AM. New York opens at 9:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T13:05:00Z").row), "CPI in 25 minutes, at 8:30 AM.")
        XCTAssertEqual(plain(market("2027-01-13T17:00:00Z").row), "Today’s big news is out. New York closes at 4:00 PM.")
        XCTAssertEqual(plain(market("2028-01-11T17:00:00Z").row), "New York closes at 4:00 PM.", "It can’t call a day quiet without its dates")
    }

    func testSessionsInWords() {
        let friday = market("2027-01-15T15:07:00Z")
        XCTAssertEqual(Session.allCases.map { plain(friday.says($0).text) }, ["7:00 PM to 1:30 AM", "Open, closes 11:30 AM", "Open, closes 4:00 PM"])
        XCTAssertEqual(Session.allCases.map { friday.says($0).open }, [false, true, true])
        // Martin Luther King Jr. Day.
        XCTAssertEqual(market("2027-01-18T15:07:00Z").says(.newYork).text, "Closed today")
    }

    func testTheNextBigDayHasAllOfIt() {
        let now = date("2027-01-15T15:07:00Z")
        let next = Releases.nextBigDay(after: TradingDay(now), now: now)
        XCTAssertEqual(next.map(\.kind), [.fed, .fedTalk])
        XCTAssertEqual(next.map(\.at), [date("2027-01-27T19:00:00Z"), date("2027-01-27T19:30:00Z")])
    }
}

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
        func facts(_ text: String) -> [String?] { Session.allCases.map { plain(market(text).fact($0)) } }
        XCTAssertEqual(facts("2027-01-15T15:07:00Z"), ["Closed", "to 11:30 AM", "to 4:00 PM"])
        XCTAssertEqual(facts("2027-01-12T07:20:00Z"), ["Closed", "from 3:00 AM", "from 9:30 AM"])
        XCTAssertEqual(facts("2027-01-18T15:07:00Z"), ["Closed", "to 11:30 AM", "Closed"], "Martin Luther King Jr. Day")
        XCTAssertEqual(facts("2027-11-26T15:07:00Z"), ["Closed", "to 11:30 AM", "to 1:00 PM"], "The day after Thanksgiving")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").dayName, "Friday, January 15")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").date(date("2027-01-27T19:00:00Z")), "Jan 27")
    }

    func testWhatTheClockSays() {
        XCTAssertEqual(market("2027-01-15T15:07:00Z").short, "1 h 23 min of London left")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").spoken, "London is open for 1 hour 23 minutes more.")
        XCTAssertEqual(market("2027-01-12T07:20:00Z").short, "London opens in 40 min")
        XCTAssertEqual(market("2027-01-12T07:20:00Z").spoken, "London opens in 40 minutes.")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").clock, "10:07")
        XCTAssertEqual(market("2027-01-15T15:07:00Z").stripSpoken, "No big news today. London is open for 1 hour 23 minutes more.")
        XCTAssertEqual(market("2027-01-16T17:00:00Z").short, "Asia opens tomorrow")
        XCTAssertEqual(plain(market("2027-01-16T17:00:00Z").spoken), "Asia opens tomorrow at 7:00 PM.")
    }

    func testWhereThingsStandOnTheClock() {
        let friday = market("2027-01-15T15:07:00Z")
        XCTAssertEqual(friday.hand!, (16 + 7.0 / 60) / 24, accuracy: 0.0001)
        XCTAssertEqual(friday.bar(.asia)!.lowerBound, 1.0 / 24, accuracy: 0.0001)
        XCTAssertEqual(friday.bar(.asia)!.upperBound, 7.5 / 24, accuracy: 0.0001)
        XCTAssertEqual(friday.bar(.london)!.upperBound, 17.5 / 24, accuracy: 0.0001)
        XCTAssertEqual(friday.quarters.map { plain($0) }, ["6 PM", "12 AM", "6 AM", "12 PM"])
        XCTAssertEqual(market("2027-01-15T15:07:00Z", "America/Los_Angeles").quarters.map { plain($0) }, ["3 PM", "9 PM", "3 AM", "9 AM"])
        XCTAssertEqual(plain(market("2027-01-15T15:07:00Z", "Asia/Kolkata").quarters[0]), "4:30 AM")
        XCTAssertNil(market("2027-01-18T15:07:00Z").bar(.newYork), "Martin Luther King Jr. Day")
        XCTAssertEqual(market("2027-11-26T15:07:00Z").bar(.newYork)!.upperBound, 19.0 / 24, accuracy: 0.0001)
        // Summer, and the March weeks when London hasn't changed its clocks yet.
        XCTAssertEqual(market("2027-07-14T15:07:00Z").bar(.asia)!.lowerBound, 2.0 / 24, accuracy: 0.0001)
        XCTAssertEqual(market("2027-03-17T15:07:00Z").bar(.london)!.lowerBound, 10.0 / 24, accuracy: 0.0001)
        // Every session of the year reads from left to right.
        for days in 0..<365 {
            let noon = market("2027-01-01T17:00:00Z").now + Double(days) * 86400
            for session in Session.allCases { _ = Market(day: TradingDay(noon), now: noon).bar(session) }
        }
    }

    /// From Friday 6 PM to Sunday 6 PM the clock shows Monday, and no hand.
    func testTheWeekendHasNoHand() {
        XCTAssertNotNil(market("2027-01-15T22:30:00Z").hand)
        XCTAssertNil(market("2027-01-15T23:30:00Z").hand)
        XCTAssertNil(market("2027-01-17T22:30:00Z").hand)
        XCTAssertEqual(market("2027-01-17T23:30:00Z").hand!, 0.5 / 24, accuracy: 0.0001)
    }

    func testTheNextBigDayHasAllOfIt() {
        let now = date("2027-01-15T15:07:00Z")
        let next = Releases.nextBigDay(after: TradingDay(now), now: now)
        XCTAssertEqual(next.map(\.kind), [.fed, .fedTalk])
        XCTAssertEqual(plain(market("2027-01-15T15:07:00Z").nextDetail(next)), "The next big one. 2:00 PM, then the Fed’s news conference at 2:30 PM.")
        XCTAssertEqual(next.map(\.at), [date("2027-01-27T19:00:00Z"), date("2027-01-27T19:30:00Z")])
    }
}

#if canImport(UIKit)
import SwiftUI

/// Pictures of the clock and the strip at hours the app's own tests don't stop at. They check nothing by themselves.
final class MarketPictures: XCTestCase {
    private static let hours = [("friday", "2027-01-15T15:07:00Z"), ("evening", "2027-01-15T01:00:00Z"), ("weekend", "2027-01-16T17:00:00Z"), ("holiday", "2027-01-18T15:07:00Z"), ("early-close", "2027-11-26T15:07:00Z"), ("noon", "2027-07-14T16:40:00Z")]

    @MainActor private func picture<Content: View>(_ name: String, width: CGFloat, dark: Bool = false, @ViewBuilder _ content: () -> Content) throws {
        let page = VStack(spacing: 12) { content() }.padding(.vertical, 12).frame(width: width).background(Color.ground).environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func market(_ text: String, zone: String = "America/New_York") -> Market {
        let now = ISO8601DateFormatter().date(from: text)!
        return Market(day: TradingDay(now), now: now, zone: TimeZone(identifier: zone)!)
    }

    @MainActor func testPictures() throws {
        for (width, dark) in [(375.0, false), (402.0, true)] {
            try picture("91m-strips-\(Int(width))", width: width, dark: dark) {
                ForEach(Self.hours, id: \.0) { hour in
                    Block { SessionStrip(market: market(hour.1)).padding(.horizontal, 14).padding(.vertical, 9) }
                }
                Block { SessionStrip(market: market(Self.hours[0].1, zone: "Asia/Kolkata")).padding(.horizontal, 14).padding(.vertical, 9) }
            }
        }
        for (index, hour) in Self.hours.enumerated() {
            let market = market(hour.1, zone: index == 5 ? "Asia/Kolkata" : "America/New_York")
            try picture("92m-clock-\(hour.0)", width: 375, dark: index == 2) {
                Block { SessionClock(market: market, news: Releases.on(market.day).map(\.at)).padding(.vertical, 8) }
            }
        }
    }
}
#endif

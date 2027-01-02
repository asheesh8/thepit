import XCTest

@testable import ThePit

/// What I add to a trade afterwards, and the ruler on Today.
final class TradeDetailsTests: XCTestCase {
    func testReadsAPriceHoweverItIsTyped() {
        XCTAssertEqual(Double(typedPrice: "21450.25"), 21_450.25)
        XCTAssertEqual(Double(typedPrice: "21,450.25"), 21_450.25)
        XCTAssertEqual(Double(typedPrice: "21,450"), 21_450)
        XCTAssertEqual(Double(typedPrice: "21450,25"), 21_450.25)
        XCTAssertNil(Double(typedPrice: ""))
        XCTAssertNil(Double(typedPrice: "0"))
    }

    func testSaysPricesAndWhatItMadeForTheRisk() {
        var trade = Trade(result: -100, market: "MNQ")
        XCTAssertNil(trade.multiple)
        trade.details = TradeDetails(entry: 21_450.25, exit: 21_431, risk: 100)
        XCTAssertEqual(trade.details?.prices, "21,450.25 to 21,431")
        XCTAssertEqual(trade.multiple?.multiple, "−1R")
        XCTAssertEqual(1.5.multiple, "+1.5R")
    }

    func testATradeSavedBeforeThereWereDetailsStillOpens() throws {
        let data = try JSONEncoder().encode(Trade(result: -5, market: "MNQ"))
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        saved["details"] = nil
        let old = try JSONSerialization.data(withJSONObject: saved)
        let trade = try JSONDecoder().decode(Trade.self, from: old)
        XCTAssertNil(trade.details)
        XCTAssertEqual(trade.result, -5)
    }

    func testTheRulerPutsNothingAtOneEndAndTheStopAtTheOther() {
        let scale = RulerScale(stop: 300, width: 308)
        XCTAssertEqual(scale.x(0), 1)
        XCTAssertEqual(scale.x(300), 307)
        XCTAssertEqual(scale.x(-50), scale.x(0))
        XCTAssertEqual(scale.ticks.last, 300)
        XCTAssertEqual(scale.ticks.count, 13)
    }

    func testTheDayCanBeClosedOnceNewYorkHasClosed() throws {
        let parser = ISO8601DateFormatter()
        let friday = TradingDay(try XCTUnwrap(parser.date(from: "2027-01-15T15:07:00Z")))
        let before = try XCTUnwrap(parser.date(from: "2027-01-15T20:59:00Z"))
        let after = try XCTUnwrap(parser.date(from: "2027-01-15T21:00:00Z"))
        XCTAssertFalse(friday.newYorkHasClosed(at: before))
        XCTAssertTrue(friday.newYorkHasClosed(at: after))
    }

    func testOnlyWhatWentWrongIsNamed() {
        XCTAssertEqual(Trade(inPlan: false, tag: .chased).planLine, "Not in my plan. I chased it.")
        XCTAssertEqual(Trade(inPlan: true, handled: .leftAlone).planLine, "In my plan.")
        XCTAssertEqual(Trade(inPlan: true, handled: .movedStop).planLine, "In my plan. I moved my stop.")
    }
}

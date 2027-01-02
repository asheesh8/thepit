import XCTest

@testable import ThePit

final class TradeFilterTests: XCTestCase {
    /// Wednesday, January 13, 2027 in New York.
    private func trade(at time: String, inPlan: Bool = true, account: UUID? = nil) throws -> Trade {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-13T\(time):00-05:00"))
        return Trade(at: date, day: TradingDay(date), result: 50, market: "MNQ", account: account, inPlan: inPlan)
    }

    func testAnEmptyFilterShowsEverything() throws {
        XCTAssertFalse(TradeFilter().isOn)
        XCTAssertTrue(TradeFilter().shows(try trade(at: "03:00", inPlan: false)))
    }

    func testTheOverlapCountsForLondonAndNewYork() throws {
        let overlap = try trade(at: "10:07")
        XCTAssertTrue(TradeFilter(session: .london).shows(overlap))
        XCTAssertTrue(TradeFilter(session: .newYork).shows(overlap))
        XCTAssertFalse(TradeFilter(session: .asia).shows(overlap))
        XCTAssertFalse(TradeFilter(session: .london).shows(try trade(at: "13:00")))
    }

    func testEveryChoiceHasToFit() throws {
        let account = UUID()
        let filter = TradeFilter(inPlan: false, account: account)
        XCTAssertTrue(filter.shows(try trade(at: "10:07", inPlan: false, account: account)))
        XCTAssertFalse(filter.shows(try trade(at: "10:07", inPlan: true, account: account)))
        XCTAssertFalse(filter.shows(try trade(at: "10:07", inPlan: false)))
    }
}

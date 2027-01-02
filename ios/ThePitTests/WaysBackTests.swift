import XCTest

@testable import ThePit

/// Back goes where the trader came from, for the pages that open from more than one place.
final class WaysBackTests: XCTestCase {
    private var ways = WaysBack()
    private let trade = UUID()

    func testATradeGoesBackToTheListItWasOpenedFrom() {
        let day = TradingDay()
        ways.leave(.dayTrades(day), for: .trade(trade))
        XCTAssertEqual(ways.fromTrade, .dayTrades(day))
        ways.leave(.tabs, for: .trade(trade))
        XCTAssertEqual(ways.fromTrade, .tabs)
    }

    func testComingBackToATradeFromItsOwnPageKeepsTheList() {
        ways.leave(.playbook(.write), for: .trade(trade))
        ways.leave(.details(trade), for: .trade(trade))
        XCTAssertEqual(ways.fromTrade, .playbook(.write))
    }

    func testADayGoesBackToTheWeekOrTheMonth() {
        let day = TradingDay()
        ways.leave(.thisWeek, for: .day(day))
        ways.leave(.dayTrades(day), for: .day(day))
        XCTAssertEqual(ways.fromDay, .thisWeek)
    }

    func testNewsGoesBackPastItsOwnList() {
        ways.leave(.plan, for: .market)
        ways.leave(.market, for: .newsList)
        ways.leave(.newsList, for: .market)
        XCTAssertEqual(ways.fromNews, .plan)
    }

    func testTheAccountPageGoesBackToPitBoss() {
        let question = Page.boss(.trade(trade))
        XCTAssertEqual(ways.fromAccount, .accountAndData)
        ways.leave(question, for: .sync)
        XCTAssertEqual(ways.fromAccount, question)
    }
}

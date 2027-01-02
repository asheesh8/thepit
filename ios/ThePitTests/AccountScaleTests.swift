import XCTest

@testable import ThePit

final class AccountScaleTests: XCTestCase {
    private func account(_ rule: LimitRule = .highestClose, balance: Int = 50_200, highest: Int? = 51_500)
        -> PropAccount
    {
        PropAccount(
            name: "Made up 50K",
            start: 50_000,
            maxLoss: 2_000,
            rule: rule,
            target: 3_000,
            balance: balance,
            highest: highest
        )
    }

    func testRunsFromWhereItFailsToWhereItPasses() throws {
        let scale = try XCTUnwrap(AccountScale(account()))
        XCTAssertEqual(scale.fails, 49_500)
        XCTAssertEqual(scale.now, 50_200)
        XCTAssertEqual(scale.highest, 51_500)
        XCTAssertEqual(scale.passes, 53_000)
        XCTAssertEqual(scale.place(49_500), 0)
        XCTAssertEqual(scale.place(53_000), 1)
        XCTAssertEqual(scale.ticks.count, 36)
    }

    func testTicksStayFewOnAWideAccount() throws {
        let wide = PropAccount(name: "Wide", start: 0, maxLoss: 90_000, rule: .fixed)
        XCTAssertLessThanOrEqual(try XCTUnwrap(AccountScale(wide)).ticks.count, 51)
    }

    func testAnUnknownOrFailedAccountHasNoScale() {
        XCTAssertNil(AccountScale(account(.unknown)))
        XCTAssertNil(AccountScale(account(balance: 49_500)))
    }

    func testAPassedAccountEndsAtItsBalance() throws {
        let scale = try XCTUnwrap(AccountScale(account(balance: 53_400, highest: 53_400)))
        XCTAssertNil(scale.passes)
        XCTAssertNil(scale.highest)
        XCTAssertEqual(scale.end, 53_400)
    }
}

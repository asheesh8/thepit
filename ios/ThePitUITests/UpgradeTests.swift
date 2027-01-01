import XCTest

/// Uses the app's real storage, not the tests' own. The upgrade job runs `testWrite` against an older version, then `testRead` against this one.
final class UpgradeTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UPGRADE"] != nil)
    }

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "No button: \(label)")
        button.tap()
    }

    private func says(_ text: String) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 10), "Not on screen: \(text)")
    }

    func testWrite() {
        app.launch()
        for answer in ["7 hours or more", "calm", "Nothing is pushing me", "No", "sober and well", "a liquidity sweep", "Asia high"] { tap(answer) }
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10)); name.tap(); name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]; room.tap(); room.typeText("1250"); tap("$1,250 left")
        for _ in 0..<3 { tap("plus most trades") }
        tap("type most you can lose"); let loss = app.textFields["Most you can lose"]
        XCTAssertTrue(loss.waitForExistence(timeout: 10)); loss.typeText("200")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Stop at $200")).firstMatch.tap(); tap("I walk away for 15 minutes")
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        tap("Start the day"); says("$200")
        tap("Lost"); for digit in "50" { tap(String(digit)) }
        for answer in ["I lost $50", "MNQ", "in my plan", "left it alone", "my next setup"] { tap(answer) }
        says("$150")
        // Leaving the app, as a person would, before the next version goes on.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
    }

    func testRead() {
        app.launch()
        says("$150")
        tap("tab Journal"); tap("Trades"); says("I lost $50"); says("MNQ")
        tap("tab Accounts"); says("Apex 50K")
        tap("tab Today")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Signed")).firstMatch.tap()
        says("I slept 7 hours or more"); says("I walk away for 15 minutes")
        print("AUDIT upgrade: the old day opened in this version")
    }
}

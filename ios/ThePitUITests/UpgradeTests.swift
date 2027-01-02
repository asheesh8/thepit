import XCTest

/// Uses the app's real storage, not the tests' own. The upgrade job runs `testWrite` against an older version, then
/// `testRead` against this one.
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
        signACheckIn()
        tap("Lost")
        for digit in "50" { tap(String(digit)) }
        for answer in ["I lost $50", "MNQ", "in my plan", "left it alone", "my next setup"] { tap(answer) }
        says("$150")
        leaveTheApp()
    }

    private func signACheckIn() {
        app.launch()
        for answer in [
            "7 hours or more", "calm", "Nothing is pushing me", "No", "sober and well", "a liquidity sweep",
            "Asia high",
        ] { tap(answer) }
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]
        room.tap()
        room.typeText("1250")
        tap("$1,250 left")
        for _ in 0..<3 { tap("plus most trades") }
        tap("type most you can lose")
        let loss = app.textFields["Most you can lose"]
        XCTAssertTrue(loss.waitForExistence(timeout: 10))
        loss.typeText("200")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Stop at $200")).firstMatch.tap()
        tap("I walk away for 15 minutes")
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        tap("Start the day")
        says("$200")
    }

    /// As a person would, before the next version goes on.
    private func leaveTheApp() {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
    }

    /// Today changes after New York closes, so the new version always opens as if it were morning.
    private func launchInTheMorning() {
        app.launchArguments = ["-morning"]
        app.launch()
    }

    func testRead() {
        launchInTheMorning()
        says("$150")
        tap("tab Journal")
        tap("Trades")
        says("I lost $50")
        says("MNQ")
        tap("tab Accounts")
        says("Apex 50K")
        tap("tab Today")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My plan")).firstMatch.tap()
        tap("How I slept and felt")
        says("I slept 7 hours or more")
        says("I walk away for 15 minutes")
        print("AUDIT upgrade: the old day opened in this version")
    }

    private func log(_ kind: String, _ digits: String, thenWants want: String? = nil) {
        tap(kind)
        for digit in digits { tap(String(digit)) }
        for answer in ["I \(kind.lowercased()) $\(digits)", "MNQ", "in my plan", "left it alone"] { tap(answer) }
        if let want { tap(want) }
    }

    /// A whole day, closed: an account known only by the dollars typed in the check-in, and three trades.
    func testWriteAClosedDay() {
        signACheckIn()
        log("Lost", "50", thenWants: "my next setup")
        says("$150")
        log("Made", "30")
        says("$180")
        log("Lost", "20", thenWants: "my next setup")
        tap("Close the day")
        for answer in ["kept my limits", "not at all", "Nothing to add"] { tap(answer) }
        app.descendants(matching: .any)["hold"].firstMatch.press(forDuration: 2)
        says("is closed.")
        checkTheAccount()
        leaveTheApp()
    }

    func testReadAClosedDay() {
        launchInTheMorning()
        says("is closed.")
        checkTheAccount()
        // What was read has to be what is saved, so it is read again.
        app.terminate()
        app.launch()
        checkTheAccount()
        print("AUDIT upgrade: the account and the closed day opened in this version")
    }

    private func checkTheAccount() {
        tap("tab Accounts")
        says("Apex 50K")
        says("$1,210")
    }
}

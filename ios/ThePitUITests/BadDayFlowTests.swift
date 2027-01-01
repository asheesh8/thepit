import XCTest

/// Taps through the bad day and takes pictures. It records what the screens say, and doesn't judge it.
final class BadDayFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch() {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed"]
        app.launch()
    }
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name; picture.lifetime = .keepAlways
        add(picture)
    }
    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button: \(label)", file: file, line: line)
        button.tap()
    }
    private func lose(_ digits: String, from start: String = "Lost") {
        tap(start)
        for digit in digits { tap(String(digit)) }
        tap("I lost $\(digits)"); tap("MNQ"); tap("in my plan"); tap("left it alone"); tap("my next setup")
    }

    /// They promised a walk, chose to stop, and then traded anyway.
    func testDoneThenAThirdLoss() {
        launch()
        lose("50"); lose("50"); tap("I’m done for today"); shot("10-done")
        tap("tab Log"); tap("Log a trade"); lose("50", from: "lost money"); shot("11-done-then-lost-again")
    }

    func testWinningItBack() {
        launch()
        lose("300"); shot("20-stopped")
        tap("tab Log"); tap("Log a trade"); tap("made money"); tap("2"); tap("5"); tap("0")
        tap("I made $250"); tap("MNQ"); tap("in my plan"); tap("left it alone"); shot("21-after-winning-it-back")
    }

    func testTradingAfterClosing() {
        launch()
        lose("100"); tap("Close the day"); tap("mostly did it"); tap("kept my limits"); tap("a little")
        tap("Yes, $50,100"); tap("Nothing to add")
        app.descendants(matching: .any)["hold"].firstMatch.press(forDuration: 2)
        tap("tab Log"); tap("Log a trade"); lose("400", from: "lost money"); shot("30-closed-then-lost-400")
        tap("tab Review"); shot("31-review-after-that")
    }
}

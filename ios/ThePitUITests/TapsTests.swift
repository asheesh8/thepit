import XCTest

/// Goes round the same screens many times and counts the taps that did nothing. Only the taps job runs it.
final class TapsTests: XCTestCase {
    func testEveryTapCounts() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TAPS"] != nil)
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed"]
        app.launch()
        var taps = 0
        var missed: [String] = []
        func tap(_ label: String, until next: String) {
            let button = app.buttons[label].firstMatch
            let after = app.buttons[next].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "No button: \(label)")
            button.tap()
            taps += 1
            if after.waitForExistence(timeout: 4) { return }
            missed.append("\(taps) \(label)")
            if button.exists { button.tap() }
            XCTAssertTrue(after.waitForExistence(timeout: 10), "Twice nothing: \(label)")
        }
        for _ in 0..<50 {
            tap("Lost", until: "1")
            tap("1", until: "I lost $1")
            tap("2", until: "I lost $12")
            tap("I lost $12", until: "short")
            tap("Back", until: "Delete")
            tap("Cancel", until: "Lost")
        }
        print("TAPS \(taps) missed \(missed.count): \(missed)")
    }
}

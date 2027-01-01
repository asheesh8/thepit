import XCTest

/// The five tabs by day, at night and in the largest text, with a picture of each.
final class TabBarTests: XCTestCase {
    private let app = XCUIApplication()
    private let tabs = ["Today", "Journal", "Accounts", "Floor", "Chats"]

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        XCUIDevice.shared.appearance = .light
    }

    func testByDay() {
        launch()
        openEveryTab(named: "T1-day")
    }

    func testAtNight() {
        XCUIDevice.shared.appearance = .dark
        launch()
        XCTAssertTrue(app.becomesDark(), "The app is still light on a dark iPhone")
        openEveryTab(named: "T2-night") { tab in
            XCTAssertTrue(self.app.becomesDark(), "\(tab) is light on a dark iPhone")
        }
    }

    func testInTheLargestText() {
        launch("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        openEveryTab(named: "T3-large")
    }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed", "-floor"] + extra
        app.launch()
    }

    /// Each tab can be hit with a thumb, says its word to VoiceOver and is the selected one once it is open.
    private func openEveryTab(named name: String, check: (String) -> Void = { _ in }) {
        for tab in tabs {
            let button = app.buttons["tab \(tab)"]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "No tab: \(tab)")
            XCTAssertEqual(button.label, tab)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            button.tap()
            XCTAssertTrue(button.wait(for: \.isSelected, toEqual: true, timeout: 5), "\(tab) didn't open")
            check(tab)
            takePicture("\(name)-\(tab.lowercased())")
        }
    }

    private func takePicture(_ name: String) {
        // The words have landed by then.
        Thread.sleep(forTimeInterval: 1.3)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

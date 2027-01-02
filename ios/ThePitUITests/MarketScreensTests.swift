import XCTest

final class MarketScreensTests: XCTestCase {
    private let app = XCUIApplication()
    private let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String], at: String) {
        app.launchArguments = ["-uitest", "-at", at] + extra
        app.launch()
    }

    private func shot(_ name: String) {
        // The words have landed by then.
        Thread.sleep(forTimeInterval: 1.3)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "No button: \(label)")
        button.tap()
    }

    private var clock: XCUIElement {
        app.descendants(matching: .any)["session clock"].firstMatch
    }

    private var clockValue: String { clock.value as? String ?? "" }

    /// Taps the outer arc at a time of the futures day.
    private func tapTheClock(hoursAfterSixPM hours: Double) {
        let angle = hours / 24 * 2 * .pi - .pi / 2
        // The arc is about 105 points from the middle on an iPhone SE.
        let away = CGVector(dx: cos(angle) * 105, dy: sin(angle) * 105)
        clock.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(away).tap()
    }

    /// A row's label holds its name and what it says.
    private func tapRow(_ name: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No row: \(name)")
        row.tap()
    }

    private func says(_ text: String) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 10), "Not on screen: \(text)")
    }

    private func toSetup() {
        tap("7 hours or more")
        tap("calm")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        XCTAssertTrue(app.buttons["a liquidity sweep"].waitForExistence(timeout: 5))
    }

    /// CPI day, January 13, 2027, 8:05 AM in New York.
    func testBigNews() {
        launch(["-demo", "-signed"], at: "2027-01-13T13:05:00Z")
        says("CPI in 25 minutes")
        shot("81m-today-cpi")
        XCTAssertFalse(
            app.staticTexts["Last session I told myself"].exists,
            "One sentence at a time, and the news comes first"
        )
        XCTAssertGreaterThanOrEqual(app.buttons["market"].frame.height, 44)
        tap("market")
        says("New York opens in 1 hour 25 minutes.")
        says("CPI, today at 8:30")
        shot("82m-news")
        tapRow("Next big news")
        says("How fast prices are rising for shoppers.")
        says("London, to 11:30")
        shot("82n-news-list")
        tap("Back to News and sessions")
        says("Next big news")
        // The corner of the button, above and beside the word.
        app.buttons["Back to Today"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Lost"].waitForExistence(timeout: 5))
    }

    /// Tuesday, January 12: nothing on the lists. London opens at 3:00 AM in New York.
    func testAQuietDay() {
        launch(["-demo", "-signed"], at: "2027-01-12T07:20:00Z")
        says("$300")
        says("told myself")
        XCTAssertFalse(app.buttons["market"].exists, "Today only speaks up when big news is close")
        shot("83m-today-quiet")
        tap("My page")
        tap("Settings")
        tapRow("News and sessions")
        says("London opens in 40 minutes.")
        says("CPI, tomorrow at 8:30")
        shot("84m-quiet")
        tapTheClock(hoursAfterSixPM: 12)
        shot("84p-london-tapped")
        XCTAssertTrue(clockValue.hasPrefix("London, 3:00"), clockValue)
        tapTheClock(hoursAfterSixPM: 4)
        XCTAssertTrue(clockValue.hasPrefix("Asia, 7:00"), clockValue)
        tapTheClock(hoursAfterSixPM: 4)
        XCTAssertEqual(clockValue, "", "A second tap brings the countdown back")
        tapRow("Next big news")
        says("Nothing on the news lists.")
        says("The next big one. 8:30")
        app.swipeUp()
        says("They can move.")
        shot("84n-sources")
        tap("Back to News and sessions")
        tap("Back to Settings")
        says("Learn to journal")
    }

    /// Today looks at the clock every 20 seconds. Once the words have landed, that must not set anything moving again.
    func testTheClockMovesNothing() {
        launch(["-demo", "-signed"], at: "2027-01-12T07:20:00Z")
        tap("Lost")
        for digit in "100" { tap(String(digit)) }
        tap("I lost $100")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap("my next setup")
        says("$200")
        Thread.sleep(forTimeInterval: 2)
        // Everything above the buttons, except the status bar, which is the phone's.
        let bottom = app.buttons["Lost"].frame.minY - 4
        XCTAssertGreaterThan(bottom, 200)
        func look() -> UIImage {
            let image = app.screenshot().image
            let scale = image.scale
            let top = 60.0
            let part = CGRect(x: 0, y: top * scale, width: image.size.width * scale, height: (bottom - top) * scale)
            return UIImage(cgImage: image.cgImage!.cropping(to: part)!)
        }
        let first = look()
        let still = first.pngData()
        let start = Date.now
        var looks = 0
        while Date.now.timeIntervalSince(start) < 23 {
            let now = look()
            looks += 1
            guard now.pngData() != still else { continue }
            for (name, image) in [("89m-before", first), ("90m-moved", now)] {
                let attachment = XCTAttachment(image: image)
                attachment.name = name
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            return XCTFail("Something moved \(Date.now.timeIntervalSince(start)) seconds in")
        }
        // A number counting again would take a second, so a look at least that often can't miss it.
        XCTAssertGreaterThan(looks, 23)
    }

    func testTheCheckIn() {
        launch(["-yesterday"], at: "2027-01-13T12:20:00Z")
        toSetup()
        says("CPI is at")
        shot("85m-check-in-cpi")
        tap("a liquidity sweep")
        XCTAssertTrue(app.buttons["Asia high"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["market warning"].exists, "Only on the one question")
        app.terminate()
        launch(["-yesterday"], at: "2027-01-12T12:20:00Z")
        toSetup()
        XCTAssertFalse(app.staticTexts["market warning"].exists, "A quiet day says nothing")
    }

    func testLargestText() {
        launch(["-yesterday"] + largest, at: "2027-01-13T12:20:00Z")
        toSetup()
        says("CPI is at")
        shot("86m-large-check-in")
        XCTAssertTrue(app.buttons["a liquidity sweep"].isHittable)
        app.terminate()
        launch(["-demo", "-signed"] + largest, at: "2027-01-13T13:05:00Z")
        says("CPI in 25 minutes")
        shot("87m-large-today")
        tap("market")
        says("New York opens in")
        shot("88m-large-news")
        app.swipeUp()
        tapRow("Next big news")
        says("How fast prices")
        shot("88n-large-news-below")
    }
}

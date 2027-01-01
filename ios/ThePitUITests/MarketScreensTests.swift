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
        says("told myself")
        XCTAssertGreaterThanOrEqual(app.buttons["market"].frame.height, 44)
        tap("market")
        says("How fast prices are rising for shoppers.")
        says("London, to 11:30")
        says("New York opens in 1 hour 25 minutes.")
        shot("82m-news")
        // The corner of the button, above and beside the word.
        app.buttons["Back to Today"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Lost"].waitForExistence(timeout: 5))
    }

    /// Tuesday, January 12: nothing on the lists. London opens at 3:00 AM in New York.
    func testAQuietDay() {
        launch(["-demo", "-signed"], at: "2027-01-12T07:20:00Z")
        says("$300")
        shot("83m-today-london")
        says("London opens in 40 minutes.")
        says("told myself")
        tap("market")
        says("Nothing on the news lists.")
        says("The next big one. 8:30")
        says("London opens in 40 minutes.")
        shot("84m-quiet")
        app.swipeUp()
        says("They can move.")
        shot("84n-sources")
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
        // The number and its sentence. The market line below may change its minutes,
        // and the status bar above is the phone's.
        let market = app.buttons["market"], lost = app.buttons["Lost"]
        let bottom = (market.exists ? market : lost).frame.minY - 4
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
        says("How fast prices")
        shot("88n-large-news-below")
    }
}

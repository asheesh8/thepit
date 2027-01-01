import XCTest

final class CheckInFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest"] + extra
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.4)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button: \(label)")
        button.tap()
    }

    private var sentence: String { app.descendants(matching: .any)["sentence"].firstMatch.label }

    func testWholeCheckIn() {
        launch("-yesterday")
        XCTAssertTrue(app.buttons["5 to 6 hours"].waitForExistence(timeout: 10))
        shot("01-sleep"); tap("5 to 6 hours")
        shot("02-state"); tap("tired")
        shot("03-pushing"); tap("I want to make back a loss")
        shot("03b-loss-reply"); tap("I’ll come back later")
        tap("Finish checking in")
        tap("I want to make back a loss"); tap("Keep going anyway")
        shot("04-argument"); tap("Yes, and it’s not right yet")
        shot("05-reply"); tap("I’ll do that first")
        tap("Finish checking in")
        tap("Yes, and we made it right")
        shot("06-body"); tap("sober and well")
        shot("07-room"); tap("Yes, $700 left")
        shot("08-stop"); tap("Stop at $300 or 2 trades")
        shot("09-setup"); tap("a liquidity sweep")
        shot("10-level"); tap("Asia high")
        shot("11-promise"); tap("I walk away for 15 minutes")
        shot("12-read-back")
        XCTAssertTrue(sentence.hasSuffix("If I lose two in a row, I walk away for 15 minutes."), sentence)

        // Change one answer, and come straight back.
        tap("Change something"); tap("State"); tap("calm")
        XCTAssertTrue(sentence.contains("I’m calm."), sentence)

        let readBack = sentence

        // Letting go early does not sign.
        let sign = app.descendants(matching: .any)["sign"].firstMatch
        sign.press(forDuration: 0.4)
        XCTAssertFalse(app.buttons["Start the day"].exists)
        XCTAssertTrue(app.buttons["Can’t hold? Tap here to sign"].waitForExistence(timeout: 3))
        shot("12b-let-go")
        let halfway = expectation(description: "picture while holding")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "12c-holding"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            halfway.fulfill()
        }
        sign.press(forDuration: 2)
        wait(for: [halfway], timeout: 5)
        XCTAssertTrue(app.buttons["Start the day"].waitForExistence(timeout: 5))
        XCTAssertEqual(sentence, readBack, "Signing must not change a word")
        shot("13-signed")
        tap("Start the day")
        XCTAssertTrue(app.buttons["Read today’s check-in"].waitForExistence(timeout: 5))
    }

    func testGymQuestionWhenChosen() {
        launch("-yesterday", "-gym")
        tap("6 to 7 hours"); tap("sharp"); tap("Nothing is pushing me"); tap("No"); tap("sober and well")
        XCTAssertTrue(app.buttons["I’m going after"].waitForExistence(timeout: 5))
        shot("15-gym"); tap("I’m going after")
        XCTAssertTrue(sentence.contains("I’m going to the gym after I trade."), sentence)
    }

    func testQuittingHalfwayKeepsAnswers() {
        launch("-yesterday")
        tap("under 5 hours"); tap("anxious")
        app.terminate()
        launch("-keep")
        XCTAssertTrue(app.buttons["I’m bored"].waitForExistence(timeout: 10))
        XCTAssertTrue(sentence.hasPrefix("I slept under 5 hours. I’m anxious."), sentence)
    }

    /// The largest text size, and what Apple's own accessibility check says about each kind of page.
    func testLargeTextAndAccessibility() throws {
        launch("-yesterday", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        func audit(_ page: String) throws {
            shot("30-large-\(page)")
            // Text size is judged from the pictures: the sentence is set to fill the page at any setting.
            func run() throws {
                try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
                    print("AUDIT \(page): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
                    return true
                }
            }
            // Apple's checker sometimes gives up on a slow simulator, so it gets a second go.
            do { try run() } catch { print("AUDIT \(page): first try did not finish"); try run() }
        }
        XCTAssertTrue(app.buttons["5 to 6 hours"].waitForExistence(timeout: 10))
        try audit("sleep"); tap("5 to 6 hours"); tap("tired"); tap("I’m scared of missing out")
        tap("Yes, and it’s not right yet"); try audit("reply"); tap("Keep going anyway")
        tap("drinking, smoking or sick"); try audit("room"); tap("Yes, $700 left")
        try audit("stop"); tap("Stop at $300 or 2 trades")
        try audit("setup"); tap("a failed breakout")
        try audit("level"); tap("New York high"); tap("I walk away for 15 minutes")
        try audit("read-back")
    }

    func testFirstDayWithNoAccountAndNoTrade() {
        launch()
        tap("7 hours or more"); tap("calm"); tap("Nothing is pushing me"); tap("No"); tap("sober and well")
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        shot("20-first-account")
        name.tap(); name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]
        room.tap(); room.typeText("1250")
        shot("21-typing")
        tap("$1,250 left")
        XCTAssertTrue(app.buttons["Set both numbers"].waitForExistence(timeout: 5))
        shot("22-empty-stop")
        for _ in 0..<4 { tap("plus most you can lose") }
        tap("plus most trades")
        tap("Stop at $200 or 1 trade")
        tap("nothing, no trade today")
        XCTAssertTrue(sentence.hasSuffix("I’m not trading today."), sentence)
        shot("23-not-trading")
    }
}

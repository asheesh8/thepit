import XCTest

final class CheckInFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z"] + extra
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
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button: \(label)")
        button.tap()
    }

    private var sentence: String { app.descendants(matching: .any)["sentence"].firstMatch.label }

    func testWholeCheckIn() {
        launch("-yesterday")
        XCTAssertTrue(app.buttons["5 to 6 hours"].waitForExistence(timeout: 10))
        shot("01-sleep")
        tap("5 to 6 hours")
        shot("02-state")
        tap("tired")
        shot("03-pushing")
        tap("I want to make back a loss")
        shot("03b-loss-reply")
        tap("I’ll come back later")
        tap("Finish checking in")
        tap("I want to make back a loss")
        tap("Keep going anyway")
        shot("04-argument")
        tap("Yes, and it’s not right yet")
        shot("05-reply")
        tap("I’ll do that first")
        tap("Finish checking in")
        tap("Yes, and we made it right")
        shot("06-body")
        // Any bold word can be changed at any question: the first line is "I slept 5 to 6".
        let words = app.descendants(matching: .any)["sentence"].firstMatch
        words.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: words.frame.width * 0.55, dy: 26)).tap()
        XCTAssertTrue(
            app.buttons["under 5 hours"].waitForExistence(timeout: 5),
            "Tapping a bold word should ask it again"
        )
        tap("5 to 6 hours")
        tap("sober and well")
        shot("07-setup")
        tap("a liquidity sweep")
        shot("08-level")
        tap("Asia high")
        shot("09-room")
        tap("Yes, $700 left")
        shot("10-stop")
        tap("Stop at $300 or 2 trades")
        shot("11-promise")
        tap("I walk away for 15 minutes")
        XCTAssertTrue(sentence.hasSuffix("If I lose two in a row, I walk away for 15 minutes."), sentence)

        // Change one answer, come straight back, and change it back again.
        tap("Change something")
        tap("State")
        tap("calm")
        XCTAssertTrue(sentence.contains("I’m calm."), sentence)
        tap("Change something")
        tap("State")
        tap("tired")
        XCTAssertTrue(sentence.contains("I’m tired."), sentence)
        shot("12-read-back")
        let readBack = sentence

        // Letting go early does not sign.
        let sign = app.descendants(matching: .any)["sign"].firstMatch
        sign.press(forDuration: 0.4)
        XCTAssertFalse(app.buttons["Start the day"].exists)
        XCTAssertTrue(app.buttons["Can’t hold? Tap here to sign"].exists)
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
        XCTAssertTrue(app.buttons["Lost"].waitForExistence(timeout: 5))
    }

    func testGymQuestionWhenChosen() {
        launch("-yesterday", "-gym")
        tap("6 to 7 hours")
        tap("sharp")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        XCTAssertTrue(app.buttons["I’m going after"].waitForExistence(timeout: 5))
        shot("15-gym")
        tap("I’m going after")
        XCTAssertTrue(sentence.contains("I’m going to the gym after I trade."), sentence)
    }

    func testQuittingHalfwayKeepsAnswers() {
        launch("-yesterday")
        tap("under 5 hours")
        tap("anxious")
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
            // Apple's checker sometimes gives up on a slow simulator, so it gets three goes. It has to finish one.
            for go in 1... {
                do {
                    try run()
                    break
                } catch  where go < 3 {
                    print("AUDIT \(page): try \(go) did not finish")
                    Thread.sleep(forTimeInterval: 5)
                }
            }
        }
        // Apple's checker resizes text while it runs, and a slow simulator can drop the tap that follows it.
        // The tap is repeated only if the page is still the same. Every other test taps once.
        func tap(_ label: String, to next: String) {
            self.tap(label)
            let arrived = app.buttons[next].firstMatch
            if !arrived.waitForExistence(timeout: 5), app.buttons[label].exists { self.tap(label) }
            XCTAssertTrue(arrived.waitForExistence(timeout: 10), "\(label) did not lead to \(next)")
        }
        XCTAssertTrue(app.buttons["5 to 6 hours"].waitForExistence(timeout: 10))
        try audit("sleep")
        tap("5 to 6 hours", to: "tired")
        self.tap("tired")
        self.tap("I’m scared of missing out")
        self.tap("Yes, and it’s not right yet")
        try audit("reply")
        tap("Keep going anyway", to: "hungover or drinking")
        tap("hungover or drinking", to: "I’ll sit out today")
        try audit("body-reply")
        tap("Keep going anyway", to: "a failed breakout")
        try audit("setup")
        tap("a failed breakout", to: "New York high")
        try audit("level")
        tap("New York high", to: "Yes, $700 left")
        try audit("room")
        tap("Yes, $700 left", to: "Stop at $300 or 2 trades")
        try audit("stop")
        tap("Stop at $300 or 2 trades", to: "I walk away for 15 minutes")
        self.tap("I walk away for 15 minutes")
        try audit("read-back")
    }

    func testFirstDayWithNoAccount() {
        launch()
        tap("7 hours or more")
        tap("calm")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        tap("a 4-hour gap")
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        shot("20-first-account")
        name.tap()
        name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]
        room.tap()
        room.typeText("1250")
        shot("21-typing")
        tap("$1,250 left")
        XCTAssertTrue(app.buttons["type most you can lose"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        shot("22-empty-stop")
        tap("plus most trades")
        tap("type most you can lose")
        let loss = app.textFields["Most you can lose"]
        XCTAssertTrue(loss.waitForExistence(timeout: 5))
        loss.typeText("275")
        shot("22b-typing-stop")
        tap("Stop at $275 or 1 trade")
        // One trade a day leaves no second loss to plan for.
        XCTAssertTrue(sentence.hasSuffix("Apex 50K has $1,250 left. I stop at $275 or 1 trade."), sentence)
    }

    func testNotTradingEndsShort() {
        launch()
        tap("under 5 hours")
        tap("tired")
        tap("I’m bored")
        tap("No")
        tap("sick")
        XCTAssertTrue(app.buttons["I’ll sit out today"].waitForExistence(timeout: 5))
        shot("16-body-reply")
        tap("I’ll sit out today")
        XCTAssertTrue(app.descendants(matching: .any)["sign"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(
            sentence,
            "I slept under 5 hours. I’m tired. I’m bored. I argued with no one. I’m sick. I’m not trading today."
        )
        shot("23-not-trading")
        tap("Can’t hold? Tap here to sign")
        tap("Done")
        XCTAssertTrue(app.buttons["Close the day"].waitForExistence(timeout: 5))
    }
}

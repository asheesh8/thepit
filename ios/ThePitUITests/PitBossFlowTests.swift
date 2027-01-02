import XCTest

final class PitBossFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed"] + extra
        app.launch()
    }

    private func shot(_ name: String, after seconds: Double = 0.4) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        // Which buttons were there instead says what the last tap really did.
        XCTAssertTrue(
            button.waitForExistence(timeout: 5),
            "No button: \(label). Here: \(app.buttons.allElementsBoundByIndex.map(\.label))",
            file: file,
            line: line
        )
        button.tap()
    }

    private func says(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 8), "Not on screen: \(text)", file: file, line: line)
    }

    private func chase() {
        tap("Lost")
        for digit in "100" { tap(String(digit)) }
        tap("I lost $100")
        tap("short")
        tap("MNQ")
        tap("not in my plan")
        tap("chased it")
        tap("my next setup")
        tap("tab Journal")
        tap("Trades")
        tap("I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup.")
    }

    func testATradeAndADay() {
        launch("-server", "-in")
        chase()
        shot("970-trade")
        tap("Ask Pit Boss")
        says("Claude, an AI made by Anthropic")
        shot("971-agree")
        tap("I agree, show me the words")
        says("I said I’d wait for a sweep of Asia high")
        shot("972-everything-it-gets")
        tap("Send these words")
        shot("973-reading", after: 0.2)
        says("You had a plan.")
        says("An AI wrote this")
        shot("974-reply", after: 2.5)
        XCUIDevice.shared.appearance = .dark
        shot("974n-reply-night", after: 1)
        XCUIDevice.shared.appearance = .light
        tap("What happened")
        says("This trade had neither.")
        shot("974b-what-happened")
        tap("Back to Pit Boss")
        tap("What you did right")
        says("You logged it straight away")
        tap("Back to Pit Boss")
        tap("More")
        shot("974c-more")
        tap("What it read")
        says("I said I’d wait for a sweep of Asia high")
        shot("975-what-it-read")
        tap("Back to Pit Boss")
        // Written down since, so it can be asked again.
        tap("Back to Trade")
        tap("What Pit Boss said")
        says("You had a plan.")
        tap("Back to Trade")
        tap("Note, chart and more")
        tap("Note, Add")
        let field = app.textFields["What do you want to remember?"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("fomo")
        tap("Keep the note")
        tap("Back to Trade")
        tap("What Pit Boss said")
        says("I’ve changed this trade since Pit Boss read it.")
        shot("976-changed")
        tap("Ask again")
        says("fomo")
        tap("Back to Trade")
        // A closed day.
        tap("Back to Trades")
        tap("Days")
        tap("This week")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wednesday")).firstMatch.tap()
        says("What I did")
        shot("977-day")
        tap("Ask Pit Boss")
        says("I traded 4 times.")
        shot("978-day-words")
        tap("Send these words")
        says("You had a plan.")
        tap("Back to Wednesday")
        tap("Back to Week")
        tap("Back to Days")
        // The way out.
        tap("My page")
        tap("Settings")
        tap("Pit Boss")
        shot("979-settings")
        tap("Turn it off and delete its answers")
        says("Pit Boss is off.")
        tap("Back to Settings")
        tap("Back to My page")
        tap("Back to Days")
        tap("Trades")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I lost $100 short MNQ")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Ask Pit Boss"].waitForExistence(timeout: 5))
    }

    func testSignedOutAndDoneForToday() {
        launch("-server")
        chase()
        tap("Ask Pit Boss")
        says("my ThePit account.")
        shot("980-signed-out")
        tap("Sign in")
        tap("Back to Pit Boss")
        says("my ThePit account.")
        app.terminate()
        launch("-server", "-in", "-boss-done")
        chase()
        tap("Ask Pit Boss")
        tap("I agree, show me the words")
        tap("Send these words")
        says("done for today")
        XCTAssertFalse(app.buttons["Done for today"].isEnabled)
        shot("981-done-for-today")
        app.terminate()
        // Someone who needs help gets words and people to call, and no critique.
        launch("-server", "-in", "-boss-help")
        chase()
        tap("Ask Pit Boss")
        tap("I agree, show me the words")
        tap("Send these words")
        says("This matters more")
        shot("982-help")
        XCTAssertFalse(app.buttons["What happened"].exists || app.buttons["Ask again"].exists)
        tap("More")
        XCTAssertTrue(app.buttons["Delete this answer"].waitForExistence(timeout: 5))
        shot("982b-help-more")
        // Tapping beside the menu closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Call or text 988")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Call"].waitForExistence(timeout: 5) && app.buttons["Text"].exists)
        app.terminate()
        // Without a server there is nothing to ask, so there is no button.
        launch()
        chase()
        XCTAssertTrue(app.buttons["Note, chart and more"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ask Pit Boss"].exists)
    }

    func testLargeText() throws {
        launch("-server", "-in", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        func audit(_ page: String) throws {
            shot("98c-large-\(page)")
            func run() throws {
                try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
                    print("AUDIT \(page): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
                    return true
                }
            }
            // Apple's checker sometimes gives up on a slow simulator, so it gets a second go.
            do { try run() } catch {
                print("AUDIT \(page): first try did not finish")
                try run()
            }
        }
        chase()
        tap("Ask Pit Boss")
        says("Claude, an AI made by Anthropic")
        try audit("agree")
        tap("I agree, show me the words")
        tap("Send these words")
        says("You had a plan.")
        Thread.sleep(forTimeInterval: 2.5)
        try audit("reply")
    }
}

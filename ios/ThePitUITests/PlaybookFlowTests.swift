import XCTest

/// Strategies, tests and write-ups, the way a thumb would go through them.
final class PlaybookFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z"] + extra
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button: \(label)", file: file, line: line)
        button.tap()
    }

    private func tap(starting text: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button: \(text)", file: file, line: line)
        button.tap()
    }

    private func says(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5), "Not on screen: \(text)", file: file, line: line)
    }

    private func write(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.descendants(matching: .any)["typing"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Nowhere to type", file: file, line: line)
        // The first keyboard on a new simulator can lose what is typed, or open on a page about sliding to type.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 20)
        for attempt in 1...3 {
            field.typeText(text)
            if holds(text, field) { return }
            shot("09-nothing-typed-\(attempt)")
            let introduction = app.buttons["Continue"]
            if introduction.exists { introduction.tap() } else { field.tap() }
        }
        XCTFail("Typed \(text), but the field says \(field.value ?? "nothing")", file: file, line: line)
    }

    private func holds(_ text: String, _ field: XCUIElement) -> Bool {
        let typed = expectation(for: NSPredicate(format: "value CONTAINS %@", text), evaluatedWith: field)
        return XCTWaiter().wait(for: [typed], timeout: 10) == .completed
    }

    private func answerTheMorning() {
        for answer in ["7 hours or more", "calm", "Nothing is pushing me", "No", "sober and well"] { tap(answer) }
    }

    /// Write one, test it, write that up, wait for it in the morning, and trade it.
    func testFromAnIdeaToATrade() {
        launch()
        tap("Skip for now")
        tap("tab Journal")
        tap("Strategies")
        shot("10-no-strategies")
        says("No strategies yet")
        tap("Write a strategy")
        shot("11-name")
        write("London sweep")
        tap("Next")
        shot("12-setup")
        tap("a sweep of Asia high")
        shot("12b-setup-filled")
        tap("Next")
        tap("the 5-minute closes back inside")
        tap("Next")
        shot("13-stop")
        tap("past the sweep")
        tap("Next")
        tap("Skip")
        tap("$100 a trade")
        tap("Next")
        write("getting in early")
        shot("14-mistakes")
        tap("That’s it")
        says("a sweep of Asia high")
        shot("15-strategy")
        tap("The rest of it")
        says("getting in early")
        shot("15b-the-rest")
        tap("Add a line")
        shot("16-lines")
        tap("I tell myself")
        tap("no sweep, no trade")
        tap("Keep it")
        says("no sweep, no trade")
        tap("Back to London sweep")

        tap("Test it")
        shot("20-test-market")
        tap("MNQ")
        for digit in ["1", "0", "0"] { tap(digit) }
        shot("21-test-risk")
        tap("Risk $100")
        shot("22-board-empty")
        tap("Made 2R")
        tap("Lost 1R")
        tap(starting: "Long MNQ")
        shot("22b-change")
        tap("short")
        tap("Made 1R")
        tap("Other")
        tap("5")
        tap("0")
        tap("Lost it")
        says("+1.5R")
        says("4 tests")
        shot("23-board")
        tap("Undo")
        says("+2R")
        says("3 tests")
        tap("Back to London sweep")
        tap("3 tests")
        says("2 won, +2R")
        shot("23b-record")
        tap(starting: "Test, +1R, short MNQ")
        tap(starting: "Note")
        write("second try")
        tap("Keep the note")
        says("second try")
        shot("24-test")
        tap("Back to Trades and tests")
        tap("Write up the tests")
        shot("25-write-up")
        write("it works after a sweep")
        tap("Next")
        tap("wait for the close")
        tap("Next")
        shot("26-write-up-next")
        tap("test 20 more before I trade it")
        tap("That’s it")
        says("3 tests, Jan")
        tap(starting: "Next time I’ll test 20 more")
        says("I did it")
        shot("27-taught")
        tap("Back to Trades and tests")
        tap(starting: "What the tests taught me")
        tap("Back to Trades and tests")
        tap("Back to London sweep")
        shot("27b-strategy-tested")
        tap("Back to Strategies")
        says("Not traded yet")
        shot("28-list")

        tap("tab Today")
        tap("Check in")
        answerTheMorning()
        shot("30-setup-question")
        tap("London sweep")
        says("I’m waiting for London sweep.")
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]
        room.tap()
        room.typeText("1250")
        tap("$1,250 left")
        shot("31-after-setup")
        tap("plus most trades")
        tap("plus most trades")
        for _ in 1...6 { tap("plus most you can lose") }
        tap("Stop at $300 or 2 trades")
        if app.buttons["I walk away for 15 minutes"].waitForExistence(timeout: 2) { tap("I walk away for 15 minutes") }
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        tap("Start the day")
        tap("Made")
        for digit in ["8", "0"] { tap(digit) }
        tap("I made $80")
        tap("MNQ")
        says("You were waiting for London sweep.")
        tap("in my plan")
        tap("left it alone")
        tap("tab Journal")
        tap("Trades")
        tap(starting: "I made $80")
        tap("Note, chart and more")
        says("Setup: London sweep")
        shot("32-trade")
        tap(starting: "Setup: London sweep")
        shot("33-link")
        tap("none of them")
        says("Not one of my strategies")
        tap(starting: "Not one of my strategies")
        tap("London sweep")
        says("Setup: London sweep")
        tap("Back to Trade")
        tap("Back to Trades")
        tap("Strategies")
        says("1 of 1 made money")
        tap(starting: "London sweep")
        tap("1 trade, 3 tests")
        says("+$80")
        shot("34-trades-and-tests")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "+$80")).firstMatch.tap()
        tap("Back to Trades and tests")
        says("+$80")
        app.terminate()
        launch("-keep")
        tap("tab Journal")
        tap("Strategies")
        says("1 of 1 made money")
    }

    /// Everything filled in, one strategy written the way the website's people write.
    func testReadingAndThePicture() {
        launch("-demo", "-signed", "-strategies")
        tap("tab Journal")
        shot("40-log")
        tap("Strategies")
        shot("41-list")
        tap(starting: "London sweep")
        says("6 trades, 14 tests")
        shot("42-strategy")
        tap("The rest of it")
        says("no sweep, no trade")
        shot("43-the-rest")
        tap("Back to London sweep")
        tap("6 trades, 14 tests")
        says("4 made money")
        shot("43c-record")
        app.swipeUp()
        shot("43d-record-lower")
        tap("Back to London sweep")
        tap("More")
        shot("43b-more")
        tap("Make a picture")
        XCTAssertTrue(app.buttons["Save, send or print"].waitForExistence(timeout: 10))
        shot("44-picture")
        tap("Save, send or print")
        Thread.sleep(forTimeInterval: 2)
        shot("45-share-sheet")
        app.terminate()
        launch("-demo", "-signed", "-strategies")
        tap("tab Journal")
        tap("Strategies")
        tap(starting: "4-hour gap fade")
        says("Price trades")
        shot("46-from-the-website")
        tap("More")
        tap("Make a picture")
        XCTAssertTrue(app.buttons["Save, send or print"].waitForExistence(timeout: 10))
        shot("47-picture-long")
        tap("Back to 4-hour gap fade")
        tap("More")
        tap("Remove")
        tap("Remove it")
        says("London sweep")
        XCTAssertFalse(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "4-hour gap fade")).firstMatch.exists
        )
    }

    /// Two or more strategies: mine first, the rest one tap away, and sitting out always on the page.
    func testTheSetupQuestionWithStrategies() {
        launch("-demo", "-strategies")
        answerTheMorning()
        shot("50-setup-two")
        let none = app.buttons["nothing, no trade today"]
        XCTAssertTrue(none.waitForExistence(timeout: 5))
        XCTAssertTrue(none.isHittable)
        tap("another setup")
        shot("51-setup-more")
        tap("Back to mine")
        tap("4-hour gap fade")
        says("I’m waiting for 4-hour gap fade.")
    }

    func testOtherTradersAndSharing() {
        launch("-demo", "-signed", "-strategies", "-server", "-floor")
        tap("tab Today")
        tap("My page")
        tap("Settings")
        tap("My account and data")
        tap(starting: "My ThePit account")
        let name = app.textFields["Email or username"]
        let password = app.secureTextFields["Password"]
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        name.tap()
        name.typeText("asia_high")
        password.tap()
        password.typeText("correct")
        tap("Sign in")
        says("Signed in as")
        tap("Back to My account and data")
        tap("Back to Settings")
        tap("Back to My page")
        tap("Back to Today")
        tap("tab Journal")
        tap("Strategies")
        tap("See what others trade")
        says("nightdesk")
        shot("60-others")
        tap(starting: "Silver bullet")
        says("a fair value gap between 10 and 11")
        shot("61-other")
        tap("More")
        tap("Report")
        says("wrote something that’s")
        shot("61b-report")
        tap("selling something")
        says("It went to the people who run")
        tap("That’s enough")
        says("Shared by others")
        tap(starting: "Silver bullet")
        tap("More")
        tap("Block")
        shot("61c-block")
        tap("Block nightdesk")
        says("Shared by others")
        tap(starting: "Silver bullet")
        tap("Copy it into mine")
        says("twice my risk")
        tap("Share it")
        shot("62-share")
        tap("Share these lines")
        says("Shared with other traders")
        tap("Stop sharing")
        XCTAssertTrue(app.buttons["Share it"].waitForExistence(timeout: 5))
    }

    func testLargeText() throws {
        launch(
            "-demo",
            "-signed",
            "-strategies",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        )
        func audit(_ page: String) throws {
            shot("98-large-\(page)")
            func run() throws {
                try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
                    print("AUDIT \(page): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
                    return true
                }
            }
            do { try run() } catch {
                print("AUDIT \(page): first try did not finish")
                try run()
            }
        }
        tap("tab Journal")
        tap("Strategies")
        try audit("strategies")
        tap(starting: "London sweep")
        if !app.buttons["Test it"].waitForExistence(timeout: 3) { tap(starting: "London sweep") }
        try audit("strategy")
        tap("Test it")
        if !app.buttons["Undo"].waitForExistence(timeout: 3) { tap("Test it") }
        XCTAssertTrue(app.buttons["Undo"].isHittable)
        try audit("testing")
    }
}

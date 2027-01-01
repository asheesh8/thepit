import XCTest

/// Calls and notices with nobody on the other end. Real calls are tested in CallMediaTests and ios/LocalServer.
final class CallScreenTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed", "-floor", "-calls"] + extra
        app.launch()
    }
    private func shot(_ name: String, after seconds: Double = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func find(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
    private func says(_ text: String, within seconds: Double = 8, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(find(text).waitForExistence(timeout: seconds), "Not on screen: \(text)", file: file, line: line) }
    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8), "No button: \(label)", file: file, line: line)
        button.tap()
    }

    /// The keyboard may still be moving after the field before, and a tap can get lost.
    private func fill(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        for _ in 0..<4 {
            field.tap()
            Thread.sleep(forTimeInterval: 0.7)
            if field.value(forKey: "hasKeyboardFocus") as? Bool == true { break }
        }
        field.typeText(text)
    }

    func testCallingFromAChat() {
        launch()
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'marcus'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8)); chat.tap()
        XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8)); shot("01c-chat")
        tap("Call marcus"); says("Calling"); shot("02c-calling")
        says("On a call, "); tap("Mute"); XCTAssertEqual(app.buttons["Mute"].firstMatch.value as? String, "on"); shot("03c-talking")
        tap("Mute"); tap("More"); XCTAssertTrue(app.buttons["Show my screen"].waitForExistence(timeout: 8)); shot("13c-more"); tap("Notes")
        app.textViews["Call notes"].firstMatch.exists ? app.textViews["Call notes"].firstMatch.typeText("Wait for the sweep. Two trades, then out.") : app.textFields["Call notes"].firstMatch.typeText("Wait for the sweep. Two trades, then out.")
        shot("04c-notes")
        tap("Back to Call"); tap("Keep using the app")
        XCTAssertTrue(app.buttons["call strip"].waitForExistence(timeout: 8)); shot("05c-strip")
        tap("call strip"); tap("Hang up")
        says("Call over"); says("Wait for the sweep"); shot("06c-notes-after")
        tap("Send it to the chat"); XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8))
    }

    func testNobodyAnswers() {
        launch("-silent")
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'marcus'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8)); chat.tap()
        tap("Call marcus"); says("answer.", within: 12); shot("11c-no-answer")
        tap("Call again"); says("Calling"); says("answer.", within: 12)
        tap("Message"); XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8))
    }

    func testAGroupCall() {
        launch("-group", "-camera")
        says("dee_trades"); says("They can see my whole screen."); shot("12c-group", after: 2)
        XCTAssertTrue(app.buttons["Stop showing my screen"].isHittable)
        tap("Hang up"); XCTAssertTrue(app.buttons["tab Today"].waitForExistence(timeout: 8))
    }

    func testAGroup() {
        launch()
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'NY open crew'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8)); chat.tap()
        tap("Notes we share")
        // What was typed in a field is its value, not its label.
        let notes = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", "Nobody trades the first five minutes")).firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 8)); shot("10c-shared-notes")
    }

    func testRinging() {
        launch("-ringing")
        says("calling."); shot("07c-ringing")
        tap("Answer"); says("On a call, "); tap("Hang up")
        XCTAssertTrue(app.buttons["tab Today"].waitForExistence(timeout: 8))
    }

    func testAChartOnTheCall() {
        launch("-talking", "-chart", "-camera")
        says("Their screen"); shot("08c-chart", after: 2)
        tap("Keep using the app"); says("On a call with marcus"); shot("09c-picture", after: 1.5)
        XCTAssertFalse(app.buttons["Their screen"].frame.intersects(find("$300").frame), "The picture covers what I can still lose")
    }

    func testNotices() {
        launch("-server")
        tap("Settings"); tap("What can interrupt me"); says("Close the day"); shot("01n-interrupt")
        tap("Back to Settings")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'ThePit account'")).firstMatch.tap()
        fill(app.textFields["Email or username"], "asia_high")
        fill(app.secureTextFields["Password"], "correct")
        tap("Sign in"); says("Signed in as")
        tap("Back to Settings"); tap("Back to Today"); shot("04n-bell")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notices'")).firstMatch.tap()
        says("You waited for the sweep"); shot("02n-notices")
        tap("What can interrupt me"); says("Direct messages"); shot("03n-interrupt")
        tap("Calls"); XCTAssertEqual(app.buttons["Calls"].firstMatch.value as? String, "off")
        tap("Back to Notices"); says("You waited for the sweep")
    }
}

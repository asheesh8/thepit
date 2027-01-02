import XCTest

/// Calls and notices with nobody on the other end. Real calls are tested in CallMediaTests and ios/LocalServer.
final class CallScreenTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments =
            ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed", "-floor", "-calls"] + extra
        app.launch()
    }
    private func shot(_ name: String, after seconds: Double = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func find(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private func says(_ text: String, within seconds: Double = 8, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(find(text).waitForExistence(timeout: seconds), "Not on screen: \(text)", file: file, line: line)
    }
    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8), "No button: \(label)", file: file, line: line)
        button.tap()
    }

    /// A slow simulator can drop everything typed while its keyboard is still coming up, so an empty field is typed
    /// again.
    private func write(_ text: String, in name: String) {
        // A field that can hold several lines is a text view on some versions of iOS and a text field on others.
        let isField = NSPredicate(
            format: "label == %@ AND elementType IN %@",
            name,
            [XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue]
        )
        let field = app.descendants(matching: .any).matching(isField).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15), "No field: \(name)")
        field.tap()
        let isWritten = NSPredicate(format: "value == %@", text)
        for _ in 0..<2 {
            field.typeText(text)
            if XCTWaiter().wait(for: [expectation(for: isWritten, evaluatedWith: field)], timeout: 5) == .completed {
                return
            }
            XCTAssertNotEqual(
                (field.value as? String)?.hasPrefix(String(text.prefix(4))),
                true,
                "Only part of it was typed"
            )
        }
        XCTFail("Nothing was typed in \(name)")
    }

    func testCallingFromAChat() {
        launch()
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'marcus'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8))
        chat.tap()
        XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8))
        shot("01c-chat")
        tap("Call marcus")
        says("Calling")
        shot("02c-calling")
        says("On a call, ")
        tap("Mute")
        XCTAssertEqual(app.buttons["Mute"].firstMatch.value as? String, "on")
        shot("03c-talking")
        tap("Mute")
        tap("More")
        XCTAssertTrue(app.buttons["Show my screen"].waitForExistence(timeout: 8))
        shot("13c-more")
        tap("Notes")
        write("Wait for the sweep. Two trades, then out.", in: "Call notes")
        shot("04c-notes")
        tap("Back to Call")
        tap("Keep using the app")
        XCTAssertTrue(app.buttons["call strip"].waitForExistence(timeout: 8))
        shot("05c-strip")
        tap("call strip")
        tap("Hang up")
        says("Call over")
        says("Wait for the sweep")
        shot("06c-notes-after")
        tap("Send it to the chat")
        XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8))
    }

    func testNobodyAnswers() {
        launch("-silent")
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'marcus'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8))
        chat.tap()
        tap("Call marcus")
        says("answer.", within: 12)
        shot("11c-no-answer")
        tap("Call again")
        says("Calling")
        says("answer.", within: 12)
        XCTAssertTrue(app.buttons["Back to marcus"].exists, "No way back to the chat")
        tap("Message")
        XCTAssertTrue(app.buttons["Call marcus"].waitForExistence(timeout: 8))
    }

    func testAGroupCall() {
        launch("-group", "-camera")
        says("dee_trades")
        says("They can see my whole screen.")
        shot("12c-group", after: 2)
        XCTAssertTrue(app.buttons["Stop showing my screen"].isHittable)
        tap("Hang up")
        XCTAssertTrue(app.buttons["tab Today"].waitForExistence(timeout: 8))
    }

    func testAGroup() {
        launch()
        tap("tab Chats")
        let chat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'NY open crew'")).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 8))
        chat.tap()
        tap("Notes we share")
        // What was typed in a field is its value, not its label.
        let notes = app.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS %@", "Nobody trades the first five minutes")
        ).firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 8))
        shot("10c-shared-notes")
    }

    func testRinging() {
        launch("-ringing")
        says("calling.")
        shot("07c-ringing")
        tap("Answer")
        says("On a call, ")
        tap("Hang up")
        XCTAssertTrue(app.buttons["tab Today"].waitForExistence(timeout: 8))
    }

    func testAChartOnTheCall() {
        launch("-talking", "-chart", "-camera")
        says("Their screen")
        shot("08c-chart", after: 2)
        tap("Keep using the app")
        says("On a call with marcus")
        shot("09c-picture", after: 1.5)
        let strip = app.buttons["call strip"]
        XCTAssertTrue(strip.isHittable, "The way back to the call")
        let picture = app.buttons["Their screen"]
        // An iPhone SE has no room under the number, so the picture stays away there on purpose.
        let isSmallPhone = app.frame.height < 700
        XCTAssertTrue(picture.exists || isSmallPhone, "There should be room for the picture")
        for words in ["$300", "left to lose today", "My plan"] {
            let found = find(words)
            XCTAssertTrue(found.exists, "Not on screen: \(words)")
            if picture.exists {
                XCTAssertFalse(picture.frame.intersects(found.frame), "The picture covers: \(words)")
            }
        }

        strip.tap()
        says("Showing a screen")
        XCTAssertTrue(find("Their screen").exists, "The chart should be back on the call page")
    }

    func testWhatCanInterruptMeWithoutAnAccount() {
        launch()
        tap("My page")
        tap("Settings")
        tap("What can interrupt me")
        says("Close the day")
        XCTAssertFalse(app.buttons["Calls"].exists, "Nobody can call without an account")
        shot("01n-interrupt")
        tap("Back to Settings")
        tap("Back to My page")
        tap("Back to Today")
    }

    func testNotices() {
        launch("-server", "-in")
        let bell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notices'")).firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 8))
        shot("04n-bell")
        bell.tap()
        says("You waited for the sweep")
        shot("02n-notices")
        tap("What can interrupt me")
        says("Direct messages")
        shot("03n-interrupt")
        tap("Calls")
        XCTAssertEqual(app.buttons["Calls"].firstMatch.value as? String, "off")
        tap("Back to Notices")
        says("You waited for the sweep")
    }
}

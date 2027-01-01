import XCTest

/// Community Needs, badges, whys and lists of links, with made-up people.
final class ExtrasTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-floor"] + extra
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
    private func says(_ text: String, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(find(text).waitForExistence(timeout: 6), "Not on screen: \(text)", file: file, line: line) }
    private func gone(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let missing = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: find(text))
        XCTAssertEqual(XCTWaiter().wait(for: [missing], timeout: 6), .completed, "Still on screen: \(text)", file: file, line: line)
    }
    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // A page takes half a second to go.
        Thread.sleep(forTimeInterval: 0.6)
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last { $0.isHittable } ?? app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), "No button: \(label)", file: file, line: line)
        // The one on top, once the page under it is out of the way.
        let ready = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last { $0.isHittable } ?? button
        ready.tap()
    }
    private func open(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), "No button with: \(text)", file: file, line: line)
        button.tap()
    }
    private func write(_ text: String, in name: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d)", name, XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "No field: \(name)", file: file, line: line)
        field.tap()
        field.typeText(text)
    }

    private func needs(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-floor", "-signed"] + extra
        app.launch()
        tap("tab Review"); tap("Settings"); shot("60x-settings"); tap("Ask for a feature"); says("See my trades by session")
    }

    func testAskingForSomething() {
        needs(); shot("61x-needs")
        tap("Me too 6"); says("Me too 7"); shot("62x-me-too")
        tap("Ask for something"); shot("63x-ask-empty"); write("a widget", in: "to filter my log"); says("Already asked for"); shot("64x-already")
        write(" for London open", in: "to filter my log"); tap("Next")
        write("I sleep through it.", in: "I trade London"); shot("65x-because"); tap("Ask for it")
        says("A widget for London open"); says("I asked"); shot("66x-asked")
        open("A widget for London open"); says("I sleep through it."); shot("67x-mine")
        tap("More"); tap("Take it down"); app.sheets.buttons["Take it down"].firstMatch.tap(); gone("I asked")
        open("Bring trades in"); says("Typing twelve trades"); shot("68x-need"); tap("More"); tap("Report"); says("wrote something that’s"); tap("Cancel"); tap("Back to Community Needs")
        tap("Built"); says("9 wanted it"); shot("69x-built"); tap("Not now"); says("Copy trades")
        tap("Back to Settings"); says("Learn to journal")
    }

    func testTheOwnerDecides() {
        needs("-owner")
        open("A widget with"); tap("More"); tap("Change its status"); shot("70x-status"); app.sheets.buttons["Being built"].firstMatch.tap()
        says("Being built"); shot("71x-owner"); tap("Back to Community Needs")
    }

    func testWhyITrade() {
        launch("-ready")
        says("Hold to sign"); XCTAssertFalse(app.descendants(matching: .any)["why"].firstMatch.exists)
        app.buttons["Can’t hold? Tap here to sign"].firstMatch.tap(); tap("Start the day")
        tap("tab Review"); tap("Settings"); open("Why I trade"); shot("72x-why-empty")
        write("to be home when my daughter gets out of school", in: "to buy a house"); shot("73x-why-writing"); tap("Keep it")
        says("Nobody else sees it."); shot("74x-why"); tap("Show it on my page"); says("It’s on my page too."); tap("Back to Settings")
        tap("tab Floor"); tap("My page"); says("I do this to be home"); says("My badges"); shot("75x-my-page")
        tap("Edit"); shot("76x-edit"); tap("Why I trade"); tap("Change it"); tap("Delete it"); says("My badges"); gone("I do this to be home")
    }

    func testTheWhyBeforeSigning() {
        launch("-why", "-ready")
        says("I do this to be home"); shot("77x-sign")
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        says("Start the day"); says("I do this to be home"); shot("78x-signed")
    }

    func testBadges() {
        launch("-signed")
        tap("tab Review"); tap("Settings"); open("My badges"); says("Only I see them."); shot("79x-badges", after: 1.5)
        app.swipeUp(); shot("80x-badges-rest"); app.swipeUp(); shot("81x-badges-end"); tap("Back to Settings"); says("Learn to journal")
    }

    func testWhatShapedSomeone() {
        launch("-signed")
        tap("tab Floor"); tap("Find someone"); open("lena_es"); says("does this to be home"); shot("82x-person")
        open("What shaped lena_es"); says("Trading in the Zone"); shot("83x-shelf")
        tap("Report Trading in the Zone"); says("wrote something that’s"); tap("Cancel"); tap("Back to lena_es"); tap("Done"); tap("Done")
        tap("My page"); tap("Edit"); tap("What shaped me"); says("A video, a book, a teacher."); shot("84x-shelf-empty")
        tap("Add something"); XCTAssertFalse(app.buttons["Next"].firstMatch.isEnabled)
        write("youtube.com/watch?v=abc", in: "youtube.com/…"); shot("85x-link"); tap("Next"); write("Marking up a chart", in: "the mentorship"); tap("Next")
        says("on youtube.com is"); shot("86x-kind"); tap("a teacher"); says("Teacher on youtube.com"); shot("87x-my-shelf")
        tap("Take off Marking up a chart"); says("A video, a book, a teacher.")
    }

    func testTheLargestText() {
        needs("-why", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"); shot("88x-large-needs")
        open("See my trades by session"); shot("89x-large-need"); tap("Back to Community Needs"); tap("Back to Settings")
        open("My badges"); shot("90x-large-badges", after: 1.5); tap("Back to Settings"); open("Why I trade"); shot("91x-large-why")
    }

    /// Apple's own accessibility checker, on the main pages.
    func testAccessibility() throws {
        let kinds: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription, .trait]
        func audit(_ page: String) throws {
            Thread.sleep(forTimeInterval: 0.8)
            try app.performAccessibilityAudit(for: kinds) { issue in
                print("AUDIT \(page): \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero)")
                return false
            }
        }
        needs(); try audit("needs")
        open("Bring trades in"); says("Typing twelve trades"); try audit("need"); tap("Back to Community Needs"); tap("Back to Settings")
        open("My badges"); says("Only I see them."); try audit("badges"); tap("Back to Settings")
        tap("tab Floor"); tap("Find someone"); open("lena_es"); open("What shaped lena_es"); says("Trading in the Zone"); try audit("shelf")
    }
}

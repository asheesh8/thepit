import XCTest

/// The Floor with made-up people.
final class FloorTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String...) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed", "-floor"] + extra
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
    private func says(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(find(text).waitForExistence(timeout: 6), "Not on screen: \(text)", file: file, line: line)
    }
    private func gone(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let missing = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: find(text))
        XCTAssertEqual(
            XCTWaiter().wait(for: [missing], timeout: 6),
            .completed,
            "Still on screen: \(text)",
            file: file,
            line: line
        )
    }
    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // A page takes half a second to go.
        Thread.sleep(forTimeInterval: 0.6)
        let button =
            app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last {
                $0.isHittable
            } ?? app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), "No button: \(label)", file: file, line: line)
        // The one on top, once the page under it is out of the way.
        let ready =
            app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last {
                $0.isHittable
            } ?? button
        ready.tap()
    }
    /// Back to the page before, whatever it is called.
    private func back(file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 0.6)
        let ways = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to'"))
        XCTAssertTrue(ways.firstMatch.waitForExistence(timeout: 6), "No way back", file: file, line: line)
        (ways.allElementsBoundByIndex.last { $0.isHittable } ?? ways.firstMatch).tap()
    }
    /// One of the things under the three squares.
    private func more(_ choice: String, file: StaticString = #filePath, line: UInt = #line) {
        tap("More", file: file, line: line)
        tap(choice, file: file, line: line)
    }
    private func open(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), "No button with: \(text)", file: file, line: line)
        button.tap()
    }
    private func write(_ text: String, in name: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "label == %@ AND (elementType == %d OR elementType == %d)",
                name,
                XCUIElement.ElementType.textField.rawValue,
                XCUIElement.ElementType.textView.rawValue
            )
        ).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "No field: \(name)", file: file, line: line)
        field.tap()
        field.typeText(text)
        // A new simulator puts an introduction over its keyboard once, and it gets in the way of the next page.
        let introduction = app.buttons["Continue"]
        if introduction.exists { introduction.tap() }
    }

    func testReadingAndReplying() {
        launch()
        tap("tab Floor")
        says("No trade is a trade.")
        shot("70f-feed")
        let plus = app.buttons["unfolded"].frame
        app.swipeUp(velocity: .slow)
        shot("70g-chart")
        XCTAssertTrue(app.buttons["folded"].exists, "It folds into a small button")
        XCTAssertEqual(app.buttons["folded"].frame, plus, "The button stays where it was")
        for _ in 0..<5 where !find("Read it all").exists { app.swipeUp(velocity: .slow) }
        open("Long one, because")
        says("for now.")
        shot("70h-longest")
        back()
        Thread.sleep(forTimeInterval: 0.8)
        app.swipeDown(velocity: .slow)
        shot("70i-unfolded")
        XCTAssertTrue(app.buttons["unfolded"].exists, "It comes back")
        for _ in 0..<4 { app.swipeDown() }
        open("I lost $150")
        shot("71f-opening", after: 0.05)
        says("Walk away for a bit")
        shot("72f-trade")
        tap("Call it out")
        says("I call this")
        shot("73f-call-out")
        tap("a good loss")
        write("You knew it.", in: "Because")
        shot("74f-because")
        tap("Say it")
        says("You knew it.")
        shot("75f-called")
        tap("Reply")
        write("See you at the open.", in: "What do you want to say?")
        shot("75g-reply-typed")
        tap("Reply")
        says("See you at the open.")
        shot("76f-replied")
        back()
        says("4 replies")
        shot("77f-back")
        tap("Props, 4")
        says("Props, 5, given")
        shot("77g-props")
    }

    func testPosting() {
        launch()
        tap("tab Floor")
        tap("Say something")
        shot("78f-write-empty")
        write("kys", in: "What happened?")
        tap("Post it")
        says("There’s a word in that")
        write(" no. Two trades, then out.", in: "What happened?")
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
        field.typeText("Two trades, then out.")
        shot("79f-write")
        tap("Post it")
        says("No trade is a trade.")
        says("Two trades, then out.")
        shot("80f-posted")
        open("Two trades, then out.")
        more("Take it down")
        app.sheets.buttons["Take it down"].firstMatch.tap()
        gone("Two trades, then out.")
    }

    func testSharingATrade() {
        launch()
        tap("tab Journal")
        tap("Trades")
        open("$75")
        tap("Share it")
        says("Everyone on the Floor will see this")
        shot("81f-share")
        tap("Share it")
        says("No replies yet")
        says("I lost $75")
        shot("81g-shared")
        more("Stop sharing")
        tap("Stop sharing")
        says("No trade is a trade.")
        gone("I lost $75")
    }

    func testPeople() {
        launch()
        tap("tab Floor")
        tap("Find someone")
        says("lena_es")
        shot("82f-people")
        open("lena_es")
        says("12 of 13")
        shot("83f-person")
        tap("Message")
        says("Once I follow back, we can chat")
        shot("83g-why-not")
        tap("Follow back")
        says("Following")
        says("Message")
        shot("84f-followed")
        more("Block")
        tap("Block lena_es")
        says("is blocked")
        shot("85f-blocked")
        back()
        gone("lena_es")
        back()
        gone("lena_es")
        tap("My page")
        says("shared trades stuck to the plan")
        shot("86f-me")
        tap("My posts")
        says("Shared a trade")
        says("Waited for the London high")
        shot("86i-my-posts")
        back()
        open("me_trading, ")
        says("Edit my page")
        says("What I trade")
        shot("86g-edit")
        tap("See it as others do")
        says("How others see my page")
        says("2 of 3 stuck to the plan")
        shot("86h-as-others")
        back()
        open("About me")
        write("Sweeps only.", in: "How I trade, in a line or two")
        shot("87f-about")
        tap("Keep it")
        says("Sweeps only.")
        back()
        says("shared trades stuck to the plan")
        tap("Settings")
        tap("My account and data")
        tap("People I blocked")
        says("lena_es")
        shot("86j-blocked")
        tap("Unblock")
        says("I haven’t blocked anyone.")
        back()
        back()
        back()
        says("shared trades stuck to the plan")
    }

    /// My page opens over any tab and goes back to it.
    func testMyPageOverToday() {
        launch()
        tap("My page")
        says("shared trades stuck to the plan")
        XCTAssertTrue(app.buttons["tab Today"].firstMatch.isSelected, "It stays on the tab it was opened from")
        tap("My posts")
        says("Waited for the London high")
        back()
        open("Badges")
        tap("Back to My page")
        tap("Settings")
        tap("Back to My page")
        shot("86k-me-over-today")
        tap("Back to Today")
        gone("stuck to the plan")
    }

    func testMyPageSignedOut() {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-signed", "-server"]
        app.launch()
        tap("My page")
        says("My ThePit account")
        says("Why I trade")
        says("Badges")
        shot("86l-me-signed-out")
        open("My ThePit account")
        tap("Back to My page")
        tap("Back to Today")
        gone("My ThePit account")
    }

    /// A strategy opened from someone's page goes back there, not to the list under Journal.
    func testStrategiesOnAPage() {
        launch("-server", "-in")
        tap("tab Floor")
        tap("Find someone")
        open("lena_es")
        open("Strategies")
        says("lena_es’s strategies")
        shot("85g-strategies")
        open("Silver bullet")
        says("a fair value gap between 10 and 11")
        shot("85h-strategy")
        back()
        says("lena_es’s strategies")
        back()
        says("12 of 13")
    }

    func testFollowingNobody() {
        launch("-nobody")
        tap("tab Floor")
        tap("Following")
        says("I don’t follow")
        shot("87g-nobody")
        // The last one has nothing to read, the first one does.
        tap("Follow")
        tap("See what they’ve said")
        says("Nobody I follow has")
        shot("87h-nothing-said")
        app.buttons.matching(NSPredicate(format: "label == 'Follow'")).firstMatch.tap()
        tap("See what they’ve said")
        gone("Nobody I follow has")
        shot("87j-somebody")
        tap("My page")
        says("No shared trades yet")
        shot("87i-me-new")
    }

    func testChats() {
        launch()
        // Known from the moment the app opens, before the Floor or Chats has been.
        let chats = app.buttons["tab Chats"]
        let isMarked = expectation(for: NSPredicate(format: "value == 'New messages'"), evaluatedWith: chats)
        XCTAssertEqual(XCTWaiter().wait(for: [isMarked], timeout: 6), .completed, "No red square on Chats")
        shot("87k-new-on-today")
        tap("tab Floor")
        tap("Chats")
        says("NY open crew")
        shot("88f-chats")
        open("marcus,")
        says("holding you to that")
        shot("89f-chat")
        write("It swept.", in: "Message marcus")
        tap("Send")
        shot("90f-sending", after: 0.05)
        says("Me: It swept.")
        Thread.sleep(forTimeInterval: 6)
        shot("91f-answered")
        back()
        tap("New chat")
        says("I’m talking to")
        tap("dee_trades")
        tap("kofi")
        shot("92f-new-chat")
        tap("Name the group")
        write("Two trades", in: "The group’s name")
        tap("Open the group")
        says("dee_trades, kofi, and me")
        shot("93f-group")
    }

    func testReporting() {
        launch()
        tap("tab Floor")
        open("I lost $150")
        more("Report")
        says("wrote something that’s")
        shot("94f-report")
        tap("harassing someone")
        says("They answer within a day")
        shot("95f-reported")
        tap("Block marcus too")
        says("We’re both still in")
        shot("95g-shared-group")
        tap("Leave it")
        gone("We’re both still in")
        back()
        says("No trade is a trade.")
        gone("I lost $150")
        tap("Chats")
        says("dee_trades")
        gone("marcus")
        gone("NY open crew")
    }

    func testTheRulesAndTheLargestText() {
        launch("-unsigned", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        tap("tab Floor")
        says("the trade, not the trader")
        shot("96f-rules")
        app.descendants(matching: .any)["hold"].firstMatch.press(forDuration: 2)
        says("No trade is a trade.")
        shot("97f-large-feed")
        open("I lost $150")
        shot("98f-large-trade")
        back()
        tap("Chats")
        shot("99f-large-chats")
        open("marcus,")
        shot("99g-large-chat")
    }

    /// On an iPhone that is set to dark.
    func testNight() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch()
        tap("tab Floor")
        says("No trade is a trade.")
        shot("69f-night-feed")
        open("I lost $150")
        says("Walk away")
        shot("69g-night-trade")
        back()
        tap("Chats")
        open("marcus,")
        says("holding you")
        shot("69h-night-chat")
    }

    /// Apple's own accessibility checker, on the main pages.
    func testAccessibility() throws {
        launch()
        tap("tab Floor")
        says("No trade is a trade.")
        let kinds: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription, .trait]
        func audit(_ page: String) throws {
            Thread.sleep(forTimeInterval: 0.8)
            try app.performAccessibilityAudit(for: kinds) { issue in
                print(
                    "AUDIT \(page): \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero)"
                )
                return false
            }
        }
        try audit("feed")
        open("I lost $150")
        says("Walk away")
        try audit("trade")
        back()
        tap("Chats")
        open("marcus,")
        says("holding you")
        try audit("chat")
    }
}

import XCTest

/// Community Needs, badges, and the whys and links on people's pages, with made-up people.
/// The pictures are numbered from 60n, so they stand together when they are sorted by name.
final class CommunityAndProfileTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    // MARK: Community Needs

    func testAskingForSomething() {
        openCommunityNeeds()
        takePicture("61n-list")
        tap("Me too 6")
        expect("Me too 7")
        takePicture("62n-me-too")

        tap("Ask for something")
        takePicture("63n-ask-empty")
        write("a widget", into: "to filter my log")
        expect("Already asked for")
        takePicture("64n-already-asked")
        write(" for London open", into: "to filter my log")
        tap("Next")
        write("I sleep through it.", into: "I trade London")
        takePicture("65n-because")
        tap("Ask for it")
        expect("A widget for London open")
        expect("I asked")
        takePicture("66n-asked")
    }

    func testTakingMyOwnDown() {
        openCommunityNeeds()
        tap("Ask for something")
        write("a darker version", into: "to filter my log")
        tap("Next")
        tap("Ask without a reason")
        tapButton(containing: "A darker version")
        expect("Asked for this")
        takePicture("67n-mine")
        tap("More")
        tap("Take it down")
        app.sheets.buttons["Take it down"].firstMatch.tap()
        expectGone("A darker version")
        expect("See my trades by session")
    }

    func testReadingAndReportingARequest() {
        openCommunityNeeds()
        tapButton(containing: "Bring trades in")
        expect("Typing twelve trades")
        takePicture("68n-request")
        tap("More")
        tap("Report")
        expect("wrote something that’s")
        tap("Cancel")
        tap("Back to Community Needs")
        tap("Built")
        expect("9 wanted it")
        takePicture("69n-built")
        tap("Not now")
        expect("Copy trades")
        tap("Back to Settings")
        expect("Learn to journal")
        tap("Back to My page")
        tap("Back to Today")
    }

    func testCommunityNeedsGoesBackToMyPage() {
        launch("-signed")
        openMyPage()
        tap("Settings")
        tap("Community Needs")
        expect("See my trades by session")
        tap("Back to Settings")
        tap("Back to My page")
        expect("Badges")
    }

    func testTheOwnerDecides() {
        openCommunityNeeds("-owner")
        tapButton(containing: "A widget with")
        tap("More")
        tap("Change its status")
        takePicture("70n-status")
        app.sheets.buttons["Being built"].firstMatch.tap()
        expect("Being built")
        takePicture("71n-owner")
        tap("Back to Community Needs")
    }

    // MARK: Why I trade

    func testWritingWhyITrade() {
        launch("-signed")
        openMyPage()
        takePicture("72n-my-page")
        tap("Why I trade")
        takePicture("73n-why-empty")
        write("to be home when my daughter gets out of school", into: "to buy a house")
        takePicture("74n-why-writing")
        tap("Keep it")
        expect("Nobody else sees it.")
        takePicture("75n-why")
        tap("Back to My page")
        expect("Badges")
    }

    func testShowingMyWhyToOthers() {
        launch("-signed", "-why")
        openMyPage()
        tap("Why I trade")
        tap("Show it on my page")
        expect("It’s on my page too.")
        tap("Back to My page")
        tapButton(containing: "me_trading")
        tap("See it as others do")
        expect("Why me_trading trades")
        takePicture("76n-seen-by-others")
        tap("Back to Edit my page")
        tap("Back to My page")
        tap("Why I trade")
        tap("Change it")
        tap("Delete it")
        tapButton(containing: "me_trading")
        tap("See it as others do")
        expect("stuck to the plan")
        expectGone("Why me_trading trades")
    }

    func testTheWhyBeforeSigning() {
        launch("-why", "-ready")
        expect("I do this to be home")
        takePicture("77n-sign")
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        expect("Start the day")
        expect("I do this to be home")
        takePicture("78n-signed")
    }

    func testSigningWithoutAWhy() {
        launch("-ready")
        expect("Hold to sign")
        XCTAssertFalse(app.descendants(matching: .any)["why"].firstMatch.exists)
    }

    // MARK: Badges and links

    func testBadges() {
        launch("-signed")
        openMyPage()
        tapButton(containing: "Badges")
        expect("Next one")
        let firstDay = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '1 day closed'"))
        XCTAssertEqual(firstDay.count, 0, "20 days closed already says it")
        takePicture("79n-badges")
        tapButton(containing: "more to earn")
        expect("so far")
        takePicture("80n-badges-rest")
        tap("Back to Badges")
        expect("Next one")
        tap("Back to My page")
    }

    func testWhySomeoneElseTrades() {
        launch("-signed")
        openLenasPage()
        expect("Why lena_es trades")
        takePicture("82n-person")
        tap("Why lena_es trades")
        expect("to be home when")
        expect("Trading in the Zone")
        takePicture("83n-links")
        tap("Report: Trading in the Zone")
        expect("wrote something that’s")
        tap("Cancel")
        tap("Back to lena_es")
        expect("Why lena_es trades")
    }

    func testAddingWhatShapedMe() {
        launch("-signed")
        openMyPage()
        tapButton(containing: "me_trading")
        takePicture("84n-edit")
        tap("What shaped me")
        expect("A video, a book, a teacher.")
        takePicture("85n-links-empty")
        tap("Add something")
        XCTAssertFalse(app.buttons["Next"].firstMatch.isEnabled)
        write("youtube.com/watch?v=abc", into: "youtube.com/…")
        takePicture("86n-address")
        tap("Next")
        write("Marking up a chart", into: "the mentorship")
        tap("Next")
        expect("on youtube.com is")
        takePicture("87n-category")
        tap("a teacher")
        expect("Teacher on youtube.com")
        takePicture("88n-my-links")
        tap("Take it off: Marking up a chart")
        expect("A video, a book, a teacher.")
    }

    // MARK: For everyone

    func testTheLargestText() {
        openCommunityNeeds(
            "-why",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        )
        takePicture("89n-large-list")
        tapButton(containing: "See my trades by session")
        takePicture("90n-large-request")
        tap("Back to Community Needs")
        openMyPage()
        tapButton(containing: "Badges")
        takePicture("91n-large-badges")
        tap("Back to My page")
        tap("Why I trade")
        takePicture("92n-large-why")
    }

    /// Apple's own accessibility checker, on the main pages.
    func testAccessibility() throws {
        openCommunityNeeds()
        try checkAccessibility(of: "list")
        tapButton(containing: "Bring trades in")
        expect("Typing twelve trades")
        try checkAccessibility(of: "request")
        tap("Back to Community Needs")
        openMyPage()
        tapButton(containing: "Badges")
        expect("Next one")
        try checkAccessibility(of: "badges")
        openLenasPage()
        tap("Why lena_es trades")
        expect("Trading in the Zone")
        try checkAccessibility(of: "links")
    }
}

// MARK: Getting around

private extension CommunityAndProfileTests {
    func launch(_ extraArguments: String...) {
        launch(with: extraArguments)
    }

    func launch(with extraArguments: [String]) {
        app.launchArguments = ["-uitest", "-at", "2027-01-01T15:07:00Z", "-demo", "-floor"] + extraArguments
        app.launch()
    }

    func openCommunityNeeds(_ extraArguments: String...) {
        launch(with: ["-signed"] + extraArguments)
        tap("My page")
        tap("Settings")
        expect("Learn to journal")
        takePicture("60n-settings", after: 0)
        tap("Community Needs")
        expect("See my trades by session")
        XCTAssertTrue(app.buttons["tab Today"].firstMatch.isSelected, "It should stay on the tab it was opened from")
    }

    func openMyPage() {
        tap("tab Floor")
        tap("My page")
        // My count comes a moment after the page and moves the rows down. A tap before that can miss its row.
        expect("stuck to the plan")
        expect("Badges")
    }

    func openLenasPage() {
        tap("tab Floor")
        tap("Find someone")
        tapButton(containing: "lena_es")
    }

    /// The button with exactly this label. Two pages can be there while one goes, so it takes the one on top.
    func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        waitForThePageToSettle()
        let first = app.buttons[label].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 6), "No button: \(label)", file: file, line: line)
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
        let onTop = matches.last { $0.isHittable } ?? first
        onTop.tap()
    }

    func tapButton(containing text: String, file: StaticString = #filePath, line: UInt = #line) {
        waitForThePageToSettle()
        let matches = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text))
        XCTAssertTrue(
            matches.firstMatch.waitForExistence(timeout: 6),
            "No button with: \(text)",
            file: file,
            line: line
        )
        let onTop = matches.allElementsBoundByIndex.last { $0.isHittable } ?? matches.firstMatch
        onTop.tap()
    }

    func write(_ text: String, into label: String, file: StaticString = #filePath, line: UInt = #line) {
        // A field that grows with its text is a text view to the tests, and a text field until then.
        let isField = NSPredicate(
            format: "label == %@ AND (elementType == %d OR elementType == %d)",
            label,
            XCUIElement.ElementType.textField.rawValue,
            XCUIElement.ElementType.textView.rawValue
        )
        let field = app.descendants(matching: .any).matching(isField).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "No field: \(label)", file: file, line: line)
        field.tap()
        field.typeText(text)
    }

    func waitForThePageToSettle() {
        Thread.sleep(forTimeInterval: 0.6)
    }
}

// MARK: Looking

private extension CommunityAndProfileTests {
    func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func expect(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let isThere = element(containing: text).waitForExistence(timeout: 6)
        XCTAssertTrue(isThere, "Not on screen: \(text)", file: file, line: line)
    }

    func expectGone(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let isGone = expectation(
            for: NSPredicate(format: "exists == false"),
            evaluatedWith: element(containing: text)
        )
        let result = XCTWaiter().wait(for: [isGone], timeout: 6)
        XCTAssertEqual(result, .completed, "Still on screen: \(text)", file: file, line: line)
    }

    func takePicture(_ name: String, after seconds: Double = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func checkAccessibility(of page: String) throws {
        waitForThePageToSettle()
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait]) { issue in
            let element = issue.element
            print("AUDIT \(page): \(issue.compactDescription) | \(element?.label ?? "-") | \(element?.frame ?? .zero)")
            // False means that the issue counts as a failure.
            return false
        }
    }
}

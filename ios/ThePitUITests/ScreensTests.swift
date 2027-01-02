import XCTest

final class ScreensTests: XCTestCase {
    private let app = XCUIApplication()
    /// Friday, January 1, 2027, 10:07 in New York.
    private let friday = "2027-01-01T15:07:00Z"

    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: String..., at: String? = nil) {
        app.launchArguments = ["-uitest", "-at", at ?? friday] + extra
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

    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        let isThere = button.waitForExistence(timeout: 5)
        // Shows whether the tap before this one counted.
        if !isThere { shot("99z-stopped") }
        XCTAssertTrue(isThere, "No button: \(label)", file: file, line: line)
        button.tap()
    }

    /// "Trades", "Days" and "Strategies" are under Journal.
    private func tab(_ name: String) {
        guard ["Trades", "Days", "Strategies"].contains(name) else { return tap("tab \(name)") }
        tap("tab Journal")
        tap(name)
    }
    private func type(_ digits: String) { for digit in digits { tap(String(digit)) } }
    private func says(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        let isThere = found.waitForExistence(timeout: 5)
        if !isThere { shot("99z-stopped") }
        XCTAssertTrue(isThere, "Not on screen: \(text)", file: file, line: line)
    }

    /// A slow simulator can drop everything typed while its keyboard is still coming up. Only an untouched field is
    /// typed again.
    private func write(_ text: String, in name: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.textFields[name]
        // The first keyboard after a launch can hold a busy simulator up. If it isn't that, leave a picture of where it
        // stopped.
        if !field.waitForExistence(timeout: 15) {
            shot("98-no-field")
            XCTFail("No field: \(name)", file: file, line: line)
            return
        }
        let empty = field.value as? String
        field.tap()
        field.typeText(text)
        let typed = NSPredicate(format: "value == %@", text)
        if XCTWaiter().wait(for: [expectation(for: typed, evaluatedWith: field)], timeout: 5) != .completed,
            field.value as? String == empty
        {
            field.typeText(text)
        }
        XCTAssertEqual(field.value as? String, text, file: file, line: line)
    }

    private func hold() { app.descendants(matching: .any)["hold"].firstMatch.press(forDuration: 2) }

    private func lose(_ digits: String, want: String, from button: String = "Lost") {
        tap(button)
        type(digits)
        tap("I lost $\(digits)")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap(want)
    }

    func testADay() {
        launch("-demo", "-signed")
        says("$300")
        shot("40-today")
        tap("My plan, a sweep of Asia high")
        says("Two losses")
        shot("40b-plan")
        tap("Back to Today")
        tap("Lost")
        shot("41-log-amount-empty")
        type("100")
        shot("42-log-amount")
        tap("I lost $100")
        shot("43-log-market")
        tap("short")
        tap("MNQ")
        shot("44-log-plan")
        tap("not in my plan")
        shot("45-log-tag")
        tap("chased it")
        shot("46-log-want")
        tap("my next setup")
        says("$200")
        says("2 more trades")
        shot("47-today-after-a-loss")
        lose("50", want: "my next setup")
        says("I said I’d walk away")
        shot("48-walk-away")
        tab("Trades")
        shot("49-log")
        tap("I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup.")
        shot("50-trade")
        tap("Note, chart and more")
        shot("50a-trade-more")
        tap("Entry, exit and risk, Add")
        shot("50b-details")
        fill(app.textFields["Got in at"], "21450.25")
        fill(app.textFields["Risked"], "100")
        tap("Keep it")
        says("21,450.25")
        says("−1R")
        shot("50c-trade-details")
        tap("Back to Trade")
        tap("Back to Trades")
        tab("Today")
        tap("I’m done for today")
        says("I chose to stop")
        shot("51-done")
        tap("Close the day")
        shot("52a-close-goal")
        tap("mostly did it")
        shot("52-close-kept")
        tap("kept my limits")
        shot("53-close-hit")
        tap("a little")
        shot("54-close-balance")
        tap("Yes, $50,050")
        shot("55-close-note")
        write("wait for the sweep", in: "Next time")
        tap("That’s it")
        shot("56-close-sign")
        hold()
        says("The day is closed.")
        shot("57-closed")
        readBackDays()
        tap("This week")
        tap("Finish the week")
        shot("60-week")
        tap("took too many trades, 1 day")
        write("two trades, then out", in: "The one change")
        shot("61-week-change")
        tap("Keep it")
    }

    /// Only the trades outside my plan, and then all of them again.
    /// Its trades stay when an account is removed, and one line in Accounts moves them to another.
    func testTradesMoveToAnotherAccount() {
        launch("-demo", "-signed")
        lose("50", want: "my next setup")
        tab("Accounts")
        tapButton(startingWith: "Topstep")
        tap("How its limit moves")
        tap("More")
        tap("Remove this account")
        tap("Remove it")
        shot("72a-trades-left-behind")
        tapButton(startingWith: "39 trades from a removed account")
        shot("72b-which-account")
        tap("Apex 50K intraday")
        says("$1,600")
        XCTAssertFalse(app.buttons["39 trades from a removed account, Move"].exists)
        tab("Trades")
        tapButton(startingWith: "I lost $50")
        tap("Note, chart and more")
        tap("Account, Apex 50K intraday")
        tap("No account")
        says("None")
        tab("Accounts")
        says("$1,650")
    }

    /// After New York closes the day can be closed from Today, and what I signed is still one tap away.
    func testAfterTheClose() {
        launch("-demo", "-signed", at: "2027-01-01T21:30:00Z")
        XCTAssertTrue(app.buttons["Close the day"].waitForExistence(timeout: 5))
        shot("44-after-the-close")
        tap("My plan, a sweep of Asia high")
        says("Two losses")

        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launch("-demo", "-signed", largest[0], largest[1], at: "2027-01-01T21:30:00Z")
        XCTAssertTrue(app.buttons["Close the day"].waitForExistence(timeout: 5))
        shot("44a-after-the-close-large")
    }

    /// "Other" lists the markets that aren't offered yet, and the code is what lands in the sentence.
    func testAnotherMarket() {
        launch("-demo", "-signed")
        tab("Trades")
        tap("Log a trade")
        tap("made money")
        type("20")
        tap("I made $20")
        shot("47a-markets")
        tap("Other")
        shot("47b-other-markets")
        tap("Another one")
        says("Which market?")
        tap("Back")
        tapButton(startingWith: "Micro Dow")
        says("MYM.")
        tap("in my plan")
        tap("left it alone")
        tab("Trades")
        shot("47c-trades-with-dow")
    }

    func testShowOnly() {
        launch("-demo", "-signed")
        tab("Trades")
        tap("Show only")
        shot("49a-show-only")
        tap("In the plan?, Any")
        tap("Not in my plan")
        tap("Account, Any")
        shot("49b-show-only-accounts")
        tapButton(startingWith: "Topstep")
        tapButton(startingWith: "Show 6 trades")
        tap("Show only, on")
        says("In the plan?, Not in my plan")
        shot("49c-show-only-chosen")
        tap("Back to Trades")
        shot("49d-hidden")
        tap("Show every trade")
        XCTAssertTrue(app.buttons["Show only"].waitForExistence(timeout: 5))
    }

    /// The month, the week, one day and everything that opens from it, and the way back from each.
    private func readBackDays() {
        tab("Days")
        says("1 of 1 day")
        shot("58-days")
        tap("This week")
        says("4 of 5 days")
        shot("58a-week")
        tapButton(startingWith: "Wednesday")
        says("What I said")
        shot("58b-day")
        tapButton(startingWith: "4 trades")
        says("My stop was")
        shot("58c-day-trades")
        tapButton(startingWith: "I lost")
        tap("Back to 4 trades")
        tap("Back to Wednesday")
        tap("My check-in")
        says("Signed")
        shot("58d-day-check-in")
        tap("Back to Wednesday")
        tap("How I closed it")
        says("It hit me")
        shot("58e-day-closed")
        tap("Back to Wednesday")
        tap("Back to Week")
        tap("Week before")
        shot("58f-week-before")
        XCTAssertFalse(app.buttons["Finish the week"].exists, "An older week offered to finish a different one")
        tap("Back to now")
        tap("Back to Days")
        tap("December")
        says("of 23 days")
        shot("59-december")
        tap("December in numbers")
        says("closed days")
        shot("59a-december-in-numbers")
        tap("Back to Days")
        tap("Back to January")
    }

    private func tapButton(startingWith words: String) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No button starts with \(words)")
        button.tap()
    }

    func testStopAndMorning() {
        launch("-demo", "-signed")
        lose("300", want: "my next setup")
        says("I said I’d stop at")
        shot("62-stopped")
        app.terminate()
        launch("-demo")
        tap("Skip for now")
        says("checked in")
        shot("63-morning")
    }

    /// Answers can be tapped while the words of the last one are still flying.
    func testQuickAnswers() {
        launch()
        for answer in [
            "5 to 6 hours", "calm", "Nothing is pushing me", "No", "sober and well", "an opening range break",
        ] { app.buttons[answer].firstMatch.tap() }
        let sentence = app.descendants(matching: .any)["sentence"].firstMatch
        XCTAssertTrue(
            sentence.label.hasPrefix(
                "I slept 5 to 6 hours. I’m calm. Nothing is pushing me. I argued with no one. I’m sober and well. I’m waiting for an opening range break, then a 5-minute entry."
            ),
            sentence.label
        )
    }

    /// Only the film job runs this, in slow motion.
    func testFilm() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] != nil)
        func pick(_ label: String, wait: Double = 7) {
            tap(label)
            Thread.sleep(forTimeInterval: wait)
        }
        launch("-yesterday", "-slow")
        Thread.sleep(forTimeInterval: 4)
        pick("5 to 6 hours")
        pick("tired")
        pick("I want to make back a loss", wait: 9)
        pick("Keep going anyway")
        pick("Yes, and we made it right")
        pick("sober and well")
        pick("a liquidity sweep")
        pick("Asia high")
        pick("Yes, $700 left")
        pick("Stop at $300 or 2 trades")
        pick("I walk away for 15 minutes", wait: 10)
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 8)
        Thread.sleep(forTimeInterval: 5)
        tap("Start the day")
        Thread.sleep(forTimeInterval: 5)
        tap("Lost")
        for digit in "100" { tap(String(digit)) }
        Thread.sleep(forTimeInterval: 2)
        pick("I lost $100")
        pick("MNQ")
        pick("not in my plan")
        pick("chased it")
        pick("my next setup", wait: 8)
        pick("Close the day")
        pick("mostly did it")
        pick("kept my limits")
        pick("a little")
        pick("Yes, $50,100", wait: 9)
        tap("Nothing to add")
        Thread.sleep(forTimeInterval: 7)
        app.descendants(matching: .any)["hold"].firstMatch.press(forDuration: 8)
        Thread.sleep(forTimeInterval: 7)
        tab("Accounts")
        pick("Add an account")
        pick("Topstep")
    }

    /// One real day with nothing filled in beforehand: check in, lose twice, walk away, close, read it back.
    func testAWholeFirstDay() {
        launch()
        tap("7 hours or more")
        tap("calm")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        tap("a liquidity sweep")
        tap("Asia high")
        let name = app.textFields["Account name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Apex 50K")
        let room = app.textFields["Dollars left"]
        room.tap()
        room.typeText("1250")
        tap("$1,250 left")
        for _ in 0..<3 { tap("plus most trades") }
        tap("type most you can lose")
        let loss = app.textFields["Most you can lose"]
        XCTAssertTrue(loss.waitForExistence(timeout: 5))
        loss.typeText("200")
        tap("Stop at $200 or 3 trades")
        tap("I walk away for 15 minutes")
        app.descendants(matching: .any)["sign"].firstMatch.press(forDuration: 2)
        tap("Start the day")
        says("$200")
        shot("31-day-open")
        lose("50", want: "my next setup")
        says("$150")
        shot("32-day-one-loss")
        lose("40", want: "my next setup")
        says("minutes")
        shot("33-day-walk")
        app.terminate()
        launch("-keep", at: "2027-01-01T15:30:00Z")
        tap("Back to my plan")
        says("$110")
        shot("34-day-back")
        tab("Days")
        tap("Close Friday")
        tap("kept my limits")
        tap("hard")
        write("wait for the sweep", in: "Next time")
        tap("That’s it")
        shot("35-day-sign")
        hold()
        // Closing it from Days goes back to Days.
        says("1 of 1 day")
        tab("Today")
        says("The day is closed.")
        tab("Days")
        shot("36-day-review")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Friday")).firstMatch.tap()
        says("What I did")
        shot("37-day-read-back")
        app.terminate()
        // Nothing is lost when the app is opened again.
        launch("-keep", at: "2027-01-01T16:00:00Z")
        says("The day is closed.")
    }

    /// The ways a bad day tries to get around the app.
    func testABadDay() {
        launch("-demo", "-signed")
        lose("250", want: "my next setup")
        says("$50")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My plan")).firstMatch.tap()
        tap("How I slept and felt")
        tap("Start the day")
        tab("Accounts")
        says("$450")
        shot("66-still-lost")
        tab("Days")
        tap("Close Friday")
        tap("did it")
        tap("kept my limits")
        tap("hard")
        tap("Yes, $49,950")
        write("stop sooner", in: "Next time")
        tap("That’s it")
        hold()
        says("1 of 1 day")
        tab("Today")
        says("The day is closed.")
        tab("Trades")
        tap("Log a trade")
        tap("lost money")
        type("20")
        tap("I lost $20")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap("my next setup")
        says("traded again")
        shot("67-after-the-close")
        tab("Trades")
        tap("Log a trade")
        tap("lost money")
        type("100")
        tap("I lost $100")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap("my money back")
        says("I’ve lost $370")
        shot("68-past-the-stop")
        tap("Close the day")
        tap("did it")
        tap("kept my limits")
        says("but went past my loss")
        shot("69-log-disagrees")
        tap("very hard")
        tap("Yes, $49,830")
        tap("That’s it")
        hold()
        says("The day is closed.")
        tab("Days")
        says("0 of 1 day")
        shot("70-a-broken-day")
        tap("This week")
        says("3 of 5 days")
    }

    /// An account known only by its room keeps its number until every rule is told.
    func testTellingTheRules() {
        launch("-demo", "-signed")
        tab("Accounts")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lucid")).firstMatch.tap()
        tap("Tell me its rules")
        tap("The limit, I don’t know")
        tap("never moves")
        type("1000")
        tap("Keep it")
        tap("Cancel")
        says("I don’t know")
        tap("The limit, I don’t know")
        tap("never moves")
        type("1000")
        tap("Keep it")
        type("24000")
        tap("Keep it")
        type("24600")
        tap("Keep it")
        tap("Back to Account")
        says("$600")
    }

    func testAnAccountRemovedByMistakeComesBack() {
        launch("-demo", "-signed")
        tab("Accounts")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lucid")).firstMatch.tap()
        tap("Tell me its rules")
        tap("More")
        tap("Remove this account")
        tap("Remove it")
        let bringBack = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bring back Lucid")).firstMatch
        XCTAssertTrue(bringBack.waitForExistence(timeout: 5))
        shot("79-bring-back")
        bringBack.tap()
        let account = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lucid")).firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertFalse(bringBack.exists)
    }

    /// The walk goes by the clock, so closing the app or locking the phone doesn't stop it.
    func testTheWalkKeepsGoingWhileTheAppIsClosed() {
        launch("-demo", "-signed")
        lose("50", want: "my next setup")
        lose("40", want: "my next setup")
        says("minutes")
        app.terminate()
        launch("-keep", at: "2027-01-01T15:14:00Z")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(
                NSPredicate(format: "label MATCHES %@", "[789] minutes .* seconds left")
            ).firstMatch.waitForExistence(timeout: 5)
        )
        shot("64-walk-later")
        app.terminate()
        launch("-keep", at: "2027-01-01T15:30:00Z")
        says("15 minutes.")
        shot("65-walk-over")
        tap("Back to my plan")
        says("$210")
    }

    func testAccounts() {
        launch("-demo", "-signed")
        tab("Accounts")
        shot("70-accounts")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Topstep")).firstMatch.tap()
        says("$700")
        shot("71-account")
        tap("Update the balance")
        type("50050")
        shot("72-balance")
        tap("It closed there")
        says("$550")
        tab("Today")
        says("$150 more than my log shows")
        shot("71b-typed-drop")
        tab("Accounts")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Topstep")).firstMatch.tap()
        tap("How its limit moves")
        shot("73-rules")
        tap("Back to Account")
        tap("Back to Accounts")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lucid")).firstMatch.tap()
        shot("74-unknown")
        tap("Back to Accounts")
        tap("Fees and payouts")
        shot("75-money")
        tap("I paid a fee")
        type("49")
        tap("$49")
        shot("76-fee-for")
        tap("something else")
        says("$309")
        tap("Back to Accounts")
        tap("Add an account")
        shot("77-add-firm")
        tap("Topstep")
        shot("78-add-plan")
        tap("50K Express Funded")
        shot("79-add-balance")
        tap("It’s new, $0")
        says("$2,000")
        shot("80-new-funded")
        tab("Accounts")
        tap("Add an account")
        tap("another firm")
        app.textFields["Firm and size"].typeText("Lucid 50K")
        tap("That’s it")
        type("50000")
        tap("That’s it")
        type("2000")
        tap("That’s it")
        shot("81-add-rule")
        tap("follows my highest close")
        type("50200")
        tap("That’s it")
        shot("82-add-highest")
        type("51000")
        tap("That’s it")
        says("$1,200")
    }

    func testEmpty() {
        launch()
        tap("Skip for now")
        shot("90-empty-today")
        tab("Trades")
        shot("91-empty-log")
        tab("Accounts")
        shot("92-empty-accounts")
        tab("Days")
        shot("93-empty-review")
        tap("My page")
        shot("93a-my-page")
        tap("Settings")
        shot("93b-settings")
        tap("Extra check-in question")
        tap("The gym")
        says("also asked about")
        shot("93c-habit")
        tap("Done")
        tap("Learn to journal")
        shot("93d-learn")
        tap("Done")
        tap("My account and data")
        tap("My data")
        shot("94-my-data")
        tap("Delete everything")
        shot("95-delete")
        hold()
        says("checked in")
    }

    /// Signing in against a stand-in server, and what deleting says afterwards.
    /// Types into a field that is already waiting for it, or taps it first.
    private func fill(_ field: XCUIElement, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(field.waitForExistence(timeout: 15), "No field", file: file, line: line)
        field.tap()
        field.typeText(text)
    }

    /// The switch itself is at the right end of its row.
    private func flip(_ label: String) {
        let toggle = app.switches[label].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "No switch: \(label)")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func openAccount(_ state: String) {
        tab("Days")
        tap("My page")
        tap("Settings")
        tap("My account and data")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'ThePit account' AND label CONTAINS %@", state))
            .firstMatch.tap()
    }

    func testThePitAccount() {
        launch("-demo", "-signed", "-server")
        says("$300")
        openAccount("Sign in")
        says("The journal works without it")
        shot("96-sign-in-empty")
        tap("What gets sent")
        says("Other traders can’t")
        shot("96a-what-gets-sent")
        tap("Back to Sign in")
        let password = app.secureTextFields["Password"]
        fill(app.textFields["Email or username"], "asia_high")
        shot("96b-sign-in")
        fill(password, "nope")
        tap("Sign in")
        says("Wrong username or password")
        shot("96c-wrong")
        fill(password, String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "correct")
        tap("Sign in")
        says("Signed in as")
        says("Last sent")
        shot("96d-account-on")
        flip("Send my check-ins too")
        says("they’re taken out of my account")
        shot("96e-check-ins-too")
        tap("Back to My account and data")
        shot("96m-account-and-data")
        tap("Back to Settings")
        shot("96l-settings")
        tap("My rules")
        says("first five minutes")
        shot("96h-rules")
        tap("Back to Settings")
        tap("My account and data")
        tap("My data")
        tap("Delete everything")
        says("from my ThePit account")
        shot("96f-delete-both")
        tap("Cancel")
        tap("Done")
        tap("Back to Settings")
        // What was written on the website is in the log, and the day's stop hasn't moved.
        tab("Trades")
        says("From the website")
        shot("96i-log")
        app.buttons["−$400. Long NQ. From the website."].firstMatch.tap()
        says("Written on the website")
        shot("96j-website-trade")
        tap("Back to Trades")
        tab("Today")
        says("$300")
        shot("96k-stop-not-moved")
        tab("Days")
        tap("My page")
        tap("Settings")
        tap("Sign out")
        tap("My account and data")
        tap("My ThePit account, Signed out")
        says("Nothing is being sent")
        shot("96g-signed-out")
    }

    func testMakingAndDeletingAnAccount() {
        launch("-demo", "-signed", "-server")
        openAccount("Sign in")
        tap("Forgot password")
        fill(app.textFields["Email"], "trader@example.com")
        shot("97-forgot")
        tap("Send me a link")
        says("a link is on its way")
        shot("97b-link-sent")
        tap("Back to signing in")
        tap("Make an account")
        let name = app.textFields["Username"]
        fill(name, "Taken")
        fill(app.textFields["Email"], "trader@example.com")
        fill(app.secureTextFields["New password"], "correct\n")
        says("already has that name")
        shot("97c-taken")
        fill(name, String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "Asia High")
        says("Other traders see asiahigh")
        shot("97d-name")
        app.secureTextFields["New password"].tap()
        shot("97e-password")
        XCTAssertTrue(app.buttons["Make my account"].isHittable)
        app.secureTextFields["New password"].typeText("\n")
        says("Signed in as")
        app.swipeUp()
        tap("Delete my account")
        says("What’s on this iPhone.")
        shot("97f-delete-account")
        hold()
        says("The journal works without it")
        shot("97g-account-gone")
        tap("Back to My account and data")
        tap("Back to Settings")
        tab("Trades")
        XCTAssertFalse(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "logged a trade"))
                .firstMatch.exists
        )
        shot("97h-log-still-here")
    }

    func testTheEmptyLogOffersWebsiteTrades() {
        launch("-server")
        tap("Skip for now")
        tab("Trades")
        says("Trades I saved on the website")
        shot("96m-empty-log")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Trades I saved'")).firstMatch.tap()
        says("The journal works without it")
        tap("Back to Trades")
        says("logged a trade")
    }

    func testAccountFormsInLargeText() {
        launch(
            "-demo",
            "-signed",
            "-server",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        )
        openAccount("Sign in")
        says("The journal works without it")
        shot("98a-large-sign-in")
        app.swipeUp()
        shot("98b-large-sign-in-end")
        tap("Make an account")
        shot("98c-large-make-account")
        fill(app.textFields["Username"], "asia_high")
        shot("98d-large-username")
        app.textFields["Email"].tap()
        app.secureTextFields["New password"].tap()
        shot("98e-large-password")
    }

    /// The same pages on an iPhone that is set to dark.
    func testNight() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch("-demo", "-signed")
        // A new simulator can ignore the switch and stay light. The workflow's two simctl changes prevent that.
        XCTAssertTrue(app.becomesDark(), "The app is still light on a dark iPhone")
        shot("N1-today")
        tab("Trades")
        shot("N2-log")
        tab("Accounts")
        shot("N3-accounts")
        tab("Days")
        shot("N4-review")
        launch()
        shot("N5-check-in")
    }

    func testLargeTextAndAccessibility() throws {
        launch("-demo", "-signed", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        func audit(_ page: String) throws {
            shot("99-large-\(page)")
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
        // The first tap after Apple's checker is sometimes lost, so it is repeated while the page is still the old one.
        func move(to name: String) {
            tab(name)
            let button = ["Trades", "Days"].contains(name) ? name : "tab \(name)"
            if !app.buttons[button].wait(for: \.isSelected, toEqual: true, timeout: 3) { tab(name) }
        }
        says("$300")
        try audit("today")
        move(to: "Trades")
        try audit("log")
        move(to: "Accounts")
        try audit("accounts")
        move(to: "Days")
        try audit("days")
        tap("December")
        tapButton(startingWith: "Wednesday, December 30")
        says("trades at most")
        try audit("day")
    }
}

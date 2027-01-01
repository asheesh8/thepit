package com.asheesh8.tradejournal

import org.junit.Test

/** Strategies, tests and write-ups, the way a thumb would go through them. */
abstract class StrategyFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    private fun Stage.answerTheMorning() {
        for (answer in
            listOf("7 hours or more", "calm", "Nothing is pushing me", "No", "sober and well")) tap(
            answer
        )
    }

    private fun Stage.openStrategies() {
        tab("Journal")
        part("Strategies")
    }

    /** Write one, test it, write that up, wait for it in the morning, and trade it. */
    @Test
    fun fromAnIdeaToATrade() = on {
        launch()
        tap("Skip for now")
        openStrategies()
        says("No strategies yet")
        shot("s10-no-strategies")
        writeLondonSweep()
        testIt()
        writeUpTheTests()
        waitForItInTheMorning()
        tradeIt()
        quit()
        launch("-keep")
        openStrategies()
        says("1 of 1 made money")
    }

    private fun Stage.writeLondonSweep() {
        tap("Write a strategy")
        shot("s11-name")
        cannot("Next")
        write("London sweep", into = "Name")
        tap("Next")
        shot("s12-setup")
        tap("a sweep of Asia high")
        shot("s12b-setup-filled")
        tap("Next")
        tap("the 5-minute closes back inside")
        tap("Next")
        shot("s13-stop")
        // Back keeps what was typed.
        tap("Back")
        write("the 5-minute closes back inside", into = "In my words")
        tap("Next")
        tap("past the sweep")
        tap("Next")
        tap("Skip")
        tap("$100 a trade")
        tap("Next")
        write("getting in early", into = "In my words")
        shot("s14-mistakes")
        tap("That’s it")
        says("a sweep of Asia high")
        shot("s15-strategy")
        tap("The rest of it")
        says("getting in early")
        shot("s15b-the-rest")
        tap("Add a line")
        shot("s16-lines")
        tap("I tell myself")
        tap("no sweep, no trade")
        tap("Keep it")
        says("no sweep, no trade")
        goBack()
    }

    private fun Stage.testIt() {
        tap("Test it")
        shot("s20-test-market")
        tap("MNQ")
        cannot("How much?")
        type("100")
        shot("s21-test-risk")
        tap("Risk $100")
        says("Scroll an old chart back")
        shot("s22-board-empty")
        tap("Made 2R")
        tap("Lost 1R")
        tap("Long MNQ, 1R is $100. Change")
        shot("s22b-change")
        tap("short")
        tap("Made 1R")
        tap("Other")
        type("50")
        tap("Lost it")
        says("+1.5R")
        says("4 tests")
        shot("s23-board")
        tap("Undo")
        says("+2R")
        says("3 tests")
        goBack()
        tap("3 tests")
        says("2 won, +2R")
        shot("s23b-record")
        tap("Test, +1R, short MNQ")
        tap("Note, Add")
        write("second try", into = "What did it teach me?")
        tap("Keep the note")
        says("second try")
        shot("s24-test")
        goBack()
    }

    private fun Stage.writeUpTheTests() {
        tap("Write up the tests")
        shot("s25-write-up")
        write("it works after a sweep", into = "In my words")
        tap("Next")
        tap("wait for the close")
        tap("Next")
        shot("s26-write-up-next")
        tap("test 20 more before I trade it")
        tap("That’s it")
        says("3 tests, Jan")
        tap("Next time I’ll test 20 more before I trade it, not done yet")
        offers("Next time I’ll test 20 more before I trade it, done")
        shot("s27-taught")
        goBack()
        tap("What the tests taught me, 1")
        goBack()
        goBack()
        shot("s27b-strategy-tested")
        goBack()
        says("Not traded yet")
        shot("s28-list")
    }

    private fun Stage.waitForItInTheMorning() {
        tab("Today")
        tap("Check in")
        answerTheMorning()
        offers("nothing, no trade today")
        shot("s30-setup-question")
        tap("London sweep")
        says("I’m waiting for London sweep.")
        write("Apex 50K", into = "Account name")
        write("1250", into = "Dollars left")
        tap("$1,250 left")
        shot("s31-after-setup")
        repeat(2) { tapTag("plus most trades") }
        repeat(6) { tapTag("plus most you can lose") }
        tap("Stop at $300 or 2 trades")
        tap("I walk away for 15 minutes")
        tap("Can’t hold? Tap here to sign")
        tap("Start the day")
        tap("My plan, London sweep")
        says("London sweep")
        // The strategy says for itself when to get in.
        gone("off the 5-minute")
        goBack()
    }

    private fun Stage.tradeIt() {
        tap("Made")
        type("80")
        tap("I made $80")
        tap("MNQ")
        says("You were waiting for London sweep.")
        tap("in my plan")
        tap("left it alone")
        tab("Journal")
        part("Trades")
        tapStarting("I made $80")
        tap("Note, chart and more")
        offers("Strategy, London sweep")
        shot("s32-trade")
        tap("Strategy, London sweep")
        shot("s33-link")
        tap("none of them")
        tap("Strategy, None of mine")
        tap("London sweep")
        offers("Strategy, London sweep")
        goBack()
        goBack()
        part("Strategies")
        tap("London sweep, 1 of 1 made money")
        tap("1 trade, 3 tests")
        says("I made $80")
        shot("s34-trades-and-tests")
        tapStarting("I made $80")
        says("+$80")
        goBack()
        offers("Write up the tests")
    }

    /** Everything filled in, one strategy written the way the website's people write. */
    @Test
    fun readingAndThePicture() = on {
        launch("-demo", "-signed", "-strategies")
        openStrategies()
        shot("s41-list")
        tapStarting("London sweep")
        says("trades, 14 tests")
        shot("s42-strategy")
        tap("The rest of it")
        says("no sweep, no trade")
        shot("s43-the-rest")
        goBack()
        open("14 tests")
        says("14 tests")
        shot("s43c-record")
        up()
        shot("s43d-record-lower")
        goBack()
        tap("More")
        shot("s43b-more")
        tap("Make a picture")
        offers("Save it")
        shot("s44-picture")
        goBack()
        goBack()
        tapStarting("4-hour gap fade")
        says("Price trades")
        shot("s46-from-the-website")
        tap("More")
        tap("Remove this strategy")
        shot("s47-remove")
        tap("Remove it")
        offers("Write a strategy")
        gone("4-hour gap fade")
    }

    /**
     * Two or more strategies: mine first, the rest one tap away, and sitting out always on the
     * page.
     */
    @Test
    fun theSetupQuestionWithStrategies() = on {
        launch("-demo", "-strategies")
        answerTheMorning()
        offers("nothing, no trade today")
        shot("s50-setup-two")
        tap("another setup")
        shot("s51-setup-more")
        tap("Back to mine")
        tap("4-hour gap fade")
        says("I’m waiting for 4-hour gap fade.")
    }

    @Test
    fun otherTradersAndSharing() = on {
        launch("-demo", "-signed", "-strategies", "-server", "-floor")
        tap("My page")
        tap("Settings")
        tap("My account and data")
        tap("My ThePit account, Off")
        tap("Sign in")
        write("asia_high", into = "Email or username")
        write("correct", into = "Password")
        tap("Sign in")
        says("Signed in as")
        openStrategiesAfter(pages = 4)
        tap("See what others trade")
        says("nightdesk")
        shot("s60-others")
        tap("Silver bullet, by nightdesk")
        says("a fair value gap between 10 and 11")
        shot("s61-other")
        tap("More")
        tap("Report it")
        says("wrote something that’s")
        shot("s61b-report")
        tap("selling something")
        says("It went to the people who run")
        tap("That’s enough")
        tap("More")
        tap("Block nightdesk")
        shot("s61c-block")
        tap("Block nightdesk")
        says("Shared by others")
        tap("Silver bullet, by nightdesk")
        tap("Copy it into mine")
        says("twice my risk")
        tap("Share it")
        shot("s62-share")
        tap("Share these lines")
        says("Shared with other traders")
        tap("Stop sharing")
        offers("Share it")
        readFromTheirPage()
    }

    /** The same strategies, from the page of the person who shares them. */
    private fun Stage.readFromTheirPage() {
        tab("Floor")
        tap("Find someone")
        tap("lena_es")
        open("Strategies, 1 shared")
        says("lena_es’s strategies")
        shot("s63-their-strategies")
        tap("Silver bullet")
        offers("Copy it into mine")
        goBack()
        goBack()
        offers("Message")
    }

    private fun Stage.openStrategiesAfter(pages: Int) {
        repeat(pages) { goBack() }
        openStrategies()
    }

    @Test
    fun pricesAndRisk() = on {
        launch("-demo", "-signed")
        tab("Journal")
        open("lost $")
        tap("Account, chart and more".takeIf { sees(it) } ?: "Note, chart and more")
        tap("Entry, exit and risk, Add")
        write("21450.25", into = "Got in at")
        write("21431", into = "Got out at")
        write("100", into = "Risked")
        shot("s70-prices")
        tap("Keep it")
        says("21,450.25 to 21,431")
        shot("s71-prices-kept")
    }

    /** Removing an account leaves its trades, and they can go to another one. */
    @Test
    fun tradesOfARemovedAccount() = on {
        launch("-demo", "-signed")
        tab("Accounts")
        tapStarting("Topstep 50K Combine")
        tap("More")
        tap("Remove this account")
        says("You can move them to another account.")
        shot("s80-remove-account")
        tap("Remove it")
        offers("Bring back Topstep 50K Combine")
        says("from a removed account")
        shot("s81-left-behind")
        open("from a removed account")
        says("Which account?")
        shot("s82-which-account")
        tap("Apex 50K intraday")
        gone("from a removed account")
    }

    @Test
    fun largeText() =
        on(largeText = true) {
            launch("-demo", "-signed", "-strategies")
            openStrategies()
            shot("s98-large-strategies")
            tapStarting("London sweep")
            offers("Test it")
            shot("s98-large-strategy")
            tap("Test it")
            offers("Undo")
            offers("Lost 1R")
            shot("s98-large-testing")
            goBack()
            open("14 tests")
            offers("Write up the tests")
            shot("s98-large-record")
        }
}

package com.asheesh8.tradejournal

import org.junit.Test

/** The trading day after the check-in. Runs on a computer and on Android phones. */
abstract class ScreenFlows {
    abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    @Test fun aDay() = on {
        launch("-demo", "-signed")
        says("$300"); shot("40-today")
        tap("Lost"); offers("How much?"); shot("41-log-amount-empty"); type("100"); shot("42-log-amount"); tap("I lost $100")
        offers("MNQ"); shot("43-log-market"); tap("short"); tap("MNQ")
        offers("not in my plan"); shot("44-log-plan"); tap("not in my plan")
        offers("chased it"); shot("45-log-tag"); tap("chased it")
        offers("my next setup"); shot("46-log-want"); tap("my next setup")
        says("$200"); says("If I lose again"); shot("47-today-after-a-loss")
        lose("50", want = "my next setup")
        says("I signed this"); shot("48-walk-away")
        tab("Log"); offers("Log a trade"); shot("49-log")
        tap("I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup."); offers("Add a note"); shot("50-trade")
        tap("Done"); tab("Today"); tap("I’m done for today"); says("I chose to stop"); shot("51-done")
        tap("Close the day"); offers("mostly did it"); shot("52a-close-goal"); tap("mostly did it"); offers("kept my limits"); shot("52-close-kept"); tap("kept my limits")
        offers("a little"); shot("53-close-hit"); tap("a little")
        offers("Yes, $50,050"); shot("54-close-balance"); tap("Yes, $50,050")
        offers("Nothing to add"); shot("55-close-note"); write("wait for the sweep", into = "Next time")
        tap("That’s it"); offers("Cancel"); shot("56-close-sign"); hold()
        says("Friday is closed."); shot("57-closed")
        tab("Review"); says("4 of 5 days"); shot("58-review")
        tapStarting("Wednesday"); says("What I said"); shot("58b-day"); tap("Done")
        tap("Week before"); offers("Back to now"); shot("58c-week-before"); tap("Back to now")
        up(); shot("59-review-patterns"); tap("Finish the week"); offers("took too many trades, 1 day"); shot("60-week")
        tap("took too many trades, 1 day"); write("two trades, then out", into = "The one change")
        shot("61-week-change"); tap("Keep it"); says("4 of 5 days")
    }

    @Test fun stopAndMorning() = on {
        launch("-demo", "-signed")
        lose("300", want = "my next setup")
        says("I said I’d stop at"); shot("62-stopped")
        quit(); launch("-demo"); tap("Skip for now")
        says("checked in"); shot("63-morning")
    }

    /** One real day with nothing filled in beforehand: check in, lose twice, walk away, close, read it back. */
    @Test fun aWholeFirstDay() = on {
        launch()
        tap("7 hours or more"); tap("calm"); tap("Nothing is pushing me"); tap("No"); tap("sober and well")
        tap("a liquidity sweep"); tap("Asia high")
        write("Apex 50K", into = "Account name"); write("1250", into = "Dollars left"); tap("$1,250 left")
        repeat(3) { tapTag("plus most trades") }
        tapTag("type most you can lose"); write("200", into = "Most you can lose")
        tap("Stop at $200 or 3 trades"); tap("I walk away for 15 minutes")
        hold()
        tap("Start the day"); says("$200"); shot("31-day-open")
        lose("50", want = "my next setup"); says("$150"); shot("32-day-one-loss")
        lose("40", want = "my next setup"); says("minutes"); shot("33-day-walk"); quit()
        launch("-keep", at = "2027-01-01T15:30:00Z")
        tap("Back to my plan"); says("$110"); shot("34-day-back")
        tap("Close the day"); tap("kept my limits"); tap("hard")
        write("wait for the sweep", into = "Next time"); tap("That’s it"); offers("Cancel"); shot("35-day-sign"); hold()
        says("Friday is closed."); tab("Review"); says("1 of 1 day"); shot("36-day-review")
        tapStarting("Friday"); says("What I did"); shot("37-day-read-back"); quit()
        // Nothing is lost when the app is opened again.
        launch("-keep", at = "2027-01-01T16:00:00Z"); says("Friday is closed.")
    }

    /** The ways a bad day tries to get around the app. */
    @Test fun aBadDay() = on {
        launch("-demo", "-signed")
        lose("250", want = "my next setup"); says("$50")
        tapStarting("Signed"); tap("Start the day"); tab("Accounts"); says("$450"); shot("66-still-lost")
        tab("Today"); tap("Close the day"); tap("did it"); tap("kept my limits"); tap("hard"); tap("Yes, $49,950")
        write("stop sooner", into = "Next time"); tap("That’s it"); hold(); says("Friday is closed.")
        tab("Log"); tap("Log a trade"); tap("lost money"); type("20"); tap("I lost $20"); tap("MNQ"); tap("in my plan"); tap("left it alone"); tap("my next setup")
        says("traded again"); shot("67-after-the-close")
        tab("Log"); tap("Log a trade"); tap("lost money"); type("100"); tap("I lost $100"); tap("MNQ"); tap("in my plan"); tap("left it alone"); tap("my money back")
        says("I’ve lost $370"); shot("68-past-the-stop")
        tap("Close the day"); tap("did it"); tap("kept my limits"); says("but went past my loss"); shot("69-log-disagrees")
        tap("very hard"); tap("Yes, $49,830"); tap("That’s it"); hold(); says("Friday is closed."); tab("Review"); says("3 of 5 days")
    }

    /** An account known only by its room keeps its number until every rule is told. */
    @Test fun tellingTheRules() = on {
        launch("-demo", "-signed")
        tab("Accounts"); tapStarting("Lucid")
        tap("Tell me its rules"); tap("The limit, I don’t know"); tap("never moves"); type("1000"); tap("Keep it"); tap("Cancel")
        says("I don’t know"); tap("The limit, I don’t know"); tap("never moves"); type("1000"); tap("Keep it")
        says("It fails at"); type("24000"); tap("Keep it"); says("It’s at"); type("24600"); tap("Keep it"); tap("Done"); says("$600")
    }

    /** The walk goes by the clock, so closing the app or locking the phone doesn't stop it. */
    @Test fun theWalkKeepsGoingWhileTheAppIsClosed() = on {
        launch("-demo", "-signed")
        lose("50", want = "my next setup"); lose("40", want = "my next setup")
        says("minutes"); quit()
        launch("-keep", at = "2027-01-01T15:14:00Z")
        saysLike("[5-9] minutes .* seconds left"); shot("64-walk-later"); quit()
        launch("-keep", at = "2027-01-01T15:30:00Z")
        says("15 minutes."); shot("65-walk-over"); tap("Back to my plan"); says("$210")
    }

    @Test fun accounts() = on {
        launch("-demo", "-signed")
        tab("Accounts"); offers("Add an account"); shot("70-accounts")
        tapStarting("Topstep"); says("$700"); shot("71-account")
        tap("Update the balance"); type("50050"); shot("72-balance"); tap("It closed there")
        says("$550"); tab("Today"); says("$150 more than my log shows"); shot("71b-typed-drop")
        tab("Accounts"); tapStarting("Topstep")
        tap("Change rules"); offers("Remove this account"); shot("73-rules"); tap("Done"); tap("Accounts")
        tapStarting("Lucid"); offers("Tell me its rules"); shot("74-unknown"); tap("Accounts")
        tap("Fees and payouts"); offers("I paid a fee"); shot("75-money"); tap("I paid a fee"); type("49"); tap("$49"); offers("something else"); shot("76-fee-for"); tap("something else")
        says("$309"); tap("Accounts")
        tap("Add an account"); offers("Topstep"); shot("77-add-firm"); tap("Topstep"); offers("50K Express Funded"); shot("78-add-plan"); tap("50K Express Funded")
        offers("It’s new, $0"); shot("79-add-balance"); tap("It’s new, $0"); says("$2,000"); shot("80-new-funded")
        tab("Accounts"); tap("Add an account"); tap("another firm")
        write("Lucid 50K", into = "Firm and size"); tap("That’s it")
        says("Lucid 50K started at"); type("50000"); tap("That’s it"); says("The most it can lose is"); type("2000"); tap("That’s it"); offers("never moves"); shot("81-add-rule")
        tap("follows my highest close"); type("50200"); tap("That’s it"); says("Its highest close was"); shot("82-add-highest"); type("51000"); tap("That’s it")
        says("$1,200")
    }

    /** A trade logged by mistake comes back out, and a note stays on the one it was written for. */
    @Test fun aNoteAndAMistake() = on {
        launch("-demo", "-signed")
        lose("120", want = "my next setup"); says("$180")
        tab("Log"); tapStarting("I lost $120"); tap("Add a note"); write("late entry", into = "What do you want to remember?"); tap("Keep the note"); says("late entry"); shot("50b-note")
        tap("Remove"); says("Remove this trade?"); shot("50c-remove"); back(); tap("Remove"); tap("Remove it")
        tab("Today"); says("$300"); tab("Accounts"); says("$700")
    }

    /** The same pages on a phone that is set to dark. */
    @Test fun night() = on {
        night(true)
        try {
            launch("-demo", "-signed")
            says("$300"); shot("N1-today"); tab("Log"); offers("Log a trade"); shot("N2-log"); tab("Accounts"); offers("Add an account"); shot("N3-accounts"); tab("Review"); offers("Settings"); shot("N4-review")
            launch(); offers("5 to 6 hours"); shot("N5-check-in"); quit()
        } finally { night(false) }
    }

    @Test fun empty() = on {
        launch()
        tap("Skip for now"); offers("Check in"); shot("90-empty-today")
        tab("Log"); says("logged a trade"); shot("91-empty-log"); tab("Accounts"); says("added an account"); shot("92-empty-accounts"); tab("Review"); says("closed a day"); shot("93-empty-review")
        tap("Settings"); offers("Learn to journal"); shot("93b-settings")
        tap("Add a habit question, off"); tap("The gym"); says("also asked about"); shot("93c-habit"); tap("Done")
        tap("Learn to journal"); says("one line a day"); shot("93d-learn"); tap("Done"); tap("My data, on this phone"); offers("Save a copy"); shot("94-my-data"); tap("Delete everything"); offers("Cancel"); shot("95-delete"); hold()
        says("checked in")
    }

    @Test fun largeText() = on(largeText = true) {
        launch("-demo", "-signed")
        says("$300"); shot("99-large-today"); tab("Log"); offers("Log a trade"); shot("99-large-log")
        tab("Accounts"); offers("Add an account"); shot("99-large-accounts"); tab("Review"); offers("Settings"); shot("99-large-review")
        tab("Today"); tap("Lost"); offers("How much?"); shot("99-large-amount"); type("10"); tap("I lost $10"); offers("MNQ"); shot("99-large-market"); tap("MNQ"); tap("not in my plan"); offers("chased it"); shot("99-large-tag")
    }
}

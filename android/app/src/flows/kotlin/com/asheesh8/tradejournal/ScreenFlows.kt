package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.vector.PathParser
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Journal
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.wait
import kotlinx.coroutines.launch
import org.junit.Assert.assertTrue
import org.junit.Test

/** The trading day after the check-in. Runs on a computer and on Android phones. */
abstract class ScreenFlows {
    abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    @Test fun aDay() = on {
        launch("-demo", "-signed")
        says("$300"); shot("40-today")
        tap("My plan, a sweep of Asia high"); says("My plan for Friday"); shot("40b-signed")
        tap("How I slept and felt"); says("Only I can see this."); shot("40b2-feelings"); goBack()
        tap("News and sessions"); says("All three sessions"); shot("40c-news"); tapStarting("Next big news"); says("No big news"); shot("40c2-news-dates"); goBack(); goBack(); goBack()
        tap("Lost"); offers("How much?"); shot("41-log-amount-empty"); type("100"); shot("42-log-amount"); tap("I lost $100")
        offers("MNQ"); shot("43-log-market"); tap("short"); tap("MNQ")
        offers("not in my plan"); shot("44-log-plan"); tap("not in my plan")
        offers("chased it"); shot("45-log-tag"); tap("chased it")
        offers("my next setup"); shot("46-log-want"); tap("my next setup")
        says("$200"); says("$200 left of my $300 stop"); shot("47-today-after-a-loss")
        lose("50", want = "my next setup")
        says("I said I’d walk away."); shot("48-walk-away")
        tab("Journal"); offers("Log a trade"); shot("49-journal")
        tap("Show only"); tap("In the plan?, Any"); offers("Not in my plan"); shot("49b-filter"); tap("Not in my plan"); offers("Show every trade"); shot("49b2-filter-set"); open(", −$"); says("Show every trade"); shot("49c-filtered"); open("Show every trade")
        tap("I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup."); says("Not in my plan. I chased it."); shot("50-trade"); tap("Note, chart and more"); offers("Note, Add"); shot("50d-trade-more"); goBack()
        goBack(); tab("Today"); tap("I’m done for today"); says("I chose to stop"); shot("51-done")
        tap("Close the day"); offers("mostly did it"); shot("52a-close-goal"); tap("mostly did it"); offers("kept my limits"); shot("52-close-kept"); tap("kept my limits")
        offers("a little"); shot("53-close-hit"); tap("a little")
        offers("Yes, $50,050"); shot("54-close-balance"); tap("Yes, $50,050")
        offers("Nothing to add"); shot("55-close-note"); write("wait for the sweep", into = "Next time")
        tap("That’s it"); offers("Cancel"); shot("56-close-sign"); hold()
        says("The day is closed."); shot("57-closed")
        tab("Journal"); part("Days"); says("1 of 1 day"); shot("58-days")
        tapStarting("This week"); offers("Finish the week"); shot("58a-week")
        tapStarting("Wednesday"); says("What I said"); shot("58b-day"); tapStarting("How I closed it"); shot("58b2-close"); goBack(); tap("My check-in"); says("Signed"); goBack(); goBack()
        tap("The week before"); shot("58c-week-before"); goBack()
        tap("The month before"); says("in December."); shot("58d-month-before"); tap("Back to January")
        tap("January in numbers"); says("Made money"); shot("59a-numbers"); tap("What my check-ins say"); says("I broke my limits on"); shot("59-patterns"); goBack(); goBack()
        tapStarting("This week"); tap("Finish the week"); offers("took too many trades, 1 day"); shot("60-week")
        tap("took too many trades, 1 day"); write("two trades, then out", into = "The one change")
        shot("61-week-change"); tap("Keep it"); says("One thing I’m changing")
    }

    /** A mistyped drawing would only show as an empty space, so each one is checked against the square it belongs in. */
    @Test fun everySymbolFillsItsSquare() {
        for (symbol in Symbol.entries) {
            for (drawing in listOf(symbol.outline, symbol.filled)) {
                val drawn = PathParser().parsePathString(drawing).toPath().getBounds()
                assertTrue("$symbol is too small", maxOf(drawn.width, drawn.height) > symbol.side * 0.5f)
                val isInside = drawn.left >= 0 && drawn.right <= symbol.side &&
                    drawn.top >= symbol.top && drawn.bottom <= symbol.top + symbol.side
                assertTrue("$symbol leaves its square", isInside)
            }
        }
    }

    @Test fun aHeldTabIsShownLarge() = on(largeText = true) {
        launch("-demo", "-signed")
        offers("Lost")
        hold(tag = "tab Journal") { shot("99-large-held-tab") }
        offers("Log a trade")
        shot("99-large-after-holding")
    }

    @Test fun aMarketOffTheShortList() = on {
        launch("-demo", "-signed")
        tap("Lost")
        type("50")
        tap("I lost $50")
        tap("short")
        tap("Other")
        offers("Another one")
        shot("43b-every-market")
        tap("Micro silver, SIL")
        tap("in my plan")
        tap("left it alone")
        tap("my next setup")
        says("$250")
        tab("Journal")
        open("I lost $50 short")
        says("Short SIL")
        says("Micro silver")
    }

    @Test fun stopAndMorning() = on {
        launch("-demo", "-signed")
        lose("300", want = "my next setup")
        says("I said I’d stop at"); shot("62-stopped")
        quit(); launch("-demo"); tap("Skip for now")
        says("checked in"); shot("63-morning")
        // Big news within the hour takes the place of last session's note, and it goes once it's out.
        quit(); launch("-demo", "-signed", at = "2027-01-13T13:05:00Z")
        says("CPI in 25 minutes"); shot("63b-news-soon"); tapStarting("CPI in 25"); says("News and sessions")
        quit(); launch("-demo", "-signed", at = "2027-01-13T13:30:00Z"); says("$300"); gone("CPI in")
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
        tab("Journal"); part("Days"); tap("Close Friday"); tap("kept my limits"); tap("hard")
        write("wait for the sweep", into = "Next time"); tap("That’s it"); offers("Cancel"); shot("35-day-sign"); hold()
        tab("Today"); says("The day is closed."); tab("Journal"); says("1 of 1 day"); shot("36-day-review")
        open("Jan 1, Kept"); says("What I did"); shot("37-day-read-back"); quit()
        // Nothing is lost when the app is opened again.
        launch("-keep", at = "2027-01-01T16:00:00Z"); says("The day is closed.")
    }

    /** The ways a bad day tries to get around the app. */
    @Test fun aBadDay() = on {
        launch("-demo", "-signed")
        lose("250", want = "my next setup"); says("$50")
        tab("Accounts"); says("$450"); shot("66-still-lost")
        tab("Journal"); part("Days"); tap("Close Friday"); tap("did it"); tap("kept my limits"); tap("hard"); tap("Yes, $49,950")
        write("stop sooner", into = "Next time"); tap("That’s it"); hold(); tab("Today"); says("The day is closed.")
        tab("Journal"); part("Trades"); tap("Log a trade"); tap("lost money"); type("20"); tap("I lost $20"); tap("MNQ"); tap("in my plan"); tap("left it alone"); tap("my next setup")
        says("traded again"); shot("67-after-the-close")
        tab("Journal"); tap("Log a trade"); tap("lost money"); type("100"); tap("I lost $100"); tap("MNQ"); tap("in my plan"); tap("left it alone"); tap("my money back")
        says("I was down \$370"); shot("68-past-the-stop")
        tap("Close the day"); tap("did it"); tap("kept my limits"); says("but went past my loss"); shot("69-log-disagrees")
        tap("very hard"); tap("Yes, $49,830"); tap("That’s it"); hold(); says("The day is closed."); tab("Journal"); part("Days"); tapStarting("This week"); says("3 of 5 days")
    }

    /** An account known only by its room keeps its number until every rule is told. */
    @Test fun tellingTheRules() = on {
        launch("-demo", "-signed")
        tab("Accounts"); tapStarting("Lucid")
        tap("Add its rules"); tap("The limit, I don’t know"); tap("never moves"); type("1000"); tap("Keep it"); tap("Cancel")
        says("I don’t know"); tap("The limit, I don’t know"); tap("never moves"); type("1000"); tap("Keep it")
        says("It fails at"); type("24000"); tap("Keep it"); says("It’s at"); type("24600"); tap("Keep it"); goBack(); says("$600")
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
        tap("How its limit moves"); says("Room gone"); shot("73a-limit"); goBack(); tap("More"); offers("Remove this account"); shot("73-more"); tap("Change its name"); offers("It fails at, $49,500"); shot("73b-rules"); goBack(); goBack()
        tapStarting("Lucid"); offers("Add its rules"); shot("74-unknown"); goBack()
        tap("Fees and payouts"); offers("I paid a fee"); shot("75-money"); tap("I paid a fee"); type("49"); tap("$49"); offers("something else"); shot("76-fee-for"); tap("something else")
        says("$309"); goBack()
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
        tab("Journal"); tapStarting("I lost $120"); tap("Note, chart and more"); tap("Note, Add"); write("late entry", into = "What do you want to remember?"); tap("Keep the note"); says("late entry"); goBack(); says("late entry"); shot("50b-note")
        tap("More"); says("Remove this trade?"); shot("50c-remove"); back(); tap("More"); tap("Remove it")
        tab("Today"); says("$300"); tab("Accounts"); says("$700")
    }

    /** Every time on the page is by the phone's own clock: the marks, the middle, the hand's words and the hours. */
    @Test fun sessionsByMyClock() = on {
        val tuesday = "2027-01-05T15:07:00Z"
        for ((zone, now, edge, closes) in listOf(listOf("America/New_York", "10:07 AM", "6 PM", "11:30 AM"), listOf("America/Los_Angeles", "7:07 AM", "3 PM", "8:30 AM"))) inZone(zone) {
            launch("-demo", "-signed", at = tuesday)
            tapStarting("My plan"); tapStarting("News and sessions")
            says("$now. A dial from $edge to $edge. London is open until $closes."); shot("40d-news-${zone.substringAfter('/')}"); tapStarting("Next big news"); saysLike("to $closes")
        }
    }

    /** The same pages on a phone that is set to dark. */
    @Test fun night() = on {
        night(true)
        try {
            launch("-demo", "-signed")
            says("$300"); shot("N1-today"); tab("Journal"); offers("Log a trade"); shot("N2-journal"); part("Days"); shot("N2b-days"); tab("Accounts"); offers("Add an account"); shot("N3-accounts"); tab("Today"); tapStarting("My plan"); tapStarting("News and sessions"); shot("N4-news")
            launch(); offers("5 to 6 hours"); shot("N5-check-in"); quit()
        } finally { night(false) }
    }

    @Test fun empty() = on {
        launch()
        tap("Skip for now"); offers("Check in"); says("Three small things"); shot("90-empty-today")
        tab("Journal"); says("Nothing logged yet"); shot("91-empty-journal"); part("Days"); says("closed a day"); shot("93-empty-days"); tab("Accounts"); says("No account yet"); shot("92-empty-accounts")
        tap("My page"); offers("Why I trade"); shot("93a-me"); tap("Settings"); shot("93b-settings")
        tap("Extra check-in question, Off"); tap("The gym"); shot("93c-habit"); goBack(); offers("Extra check-in question, The gym")
        tap("Learn to journal"); says("one line a day"); shot("93d-learn"); goBack(); tap("My account and data"); tap("My data, On this phone"); offers("Save a copy"); shot("94-my-data"); tap("Delete everything"); offers("Cancel"); shot("95-delete"); hold()
        says("Three small things")
    }

    @Test fun largeText() = on(largeText = true) {
        launch("-demo", "-signed")
        says("$300"); shot("99-large-today"); tapStarting("My plan"); shot("99-large-signed"); goBack(); tab("Journal"); offers("Log a trade"); shot("99-large-journal"); part("Days"); shot("99-large-days")
        tab("Accounts"); offers("Add an account"); shot("99-large-accounts"); tap("My page"); tap("Settings"); shot("99-large-settings")
        tab("Today"); tap("Lost"); offers("How much?"); shot("99-large-amount"); type("10"); tap("I lost $10"); offers("MNQ"); shot("99-large-market"); tap("MNQ"); tap("not in my plan"); offers("chased it"); shot("99-large-tag")
    }
}

package com.asheesh8.tradejournal

import kotlinx.coroutines.launch
import org.junit.Test

/** Today: stopped, on a walk, and after New York has closed. */
abstract class TodayFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    // A Wednesday. New York keeps no hours on the holiday the other samples use.
    private val afterNewYorkCloses = "2027-01-13T21:30:00Z"

    @Test
    fun closeTheDayAndMyPlanAreBothThere() = on {
        launch("-demo", "-signed")
        says("Last session I told myself")
        quit()

        launch("-demo", "-signed", at = afterNewYorkCloses)
        offers("Close the day")
        offers("My plan, a sweep of Asia high")
        gone("Last session I told myself")
        shot("200-after-the-close")

        lose("50", want = "my next setup")
        tab("Today")
        offers("Close the day")
        shot("201-after-the-close-and-a-loss")
        tap("My plan, a sweep of Asia high")
        says("Wait for")
    }

    @Test
    fun theyAreThereInTheLargestTextToo() =
        on(largeText = true) {
            launch("-demo", "-signed", at = afterNewYorkCloses)
            offers("Close the day")
            offers("My plan")
            shot("202-after-the-close-large")
        }

    @Test
    fun stopAndMorning() = on {
        launch("-demo", "-signed")
        lose("300", want = "my next setup")
        says("I said I’d stop at")
        shot("62-stopped")
        quit()
        launch("-demo")
        tap("Skip for now")
        says("checked in")
        shot("63-morning")
        // Big news within the hour takes the place of last session's note, and it goes once it's out.
        quit()
        launch("-demo", "-signed", at = "2027-01-13T13:05:00Z")
        says("CPI in 25 minutes")
        shot("63b-news-soon")
        tapStarting("CPI in 25")
        says("News and sessions")
        quit()
        launch("-demo", "-signed", at = "2027-01-13T13:30:00Z")
        says("$300")
        gone("CPI in")
    }

    /** The ways a bad day tries to get around the app. */
    @Test
    fun aBadDay() = on {
        launch("-demo", "-signed")
        lose("250", want = "my next setup")
        says("$50")
        tab("Accounts")
        says("$450")
        shot("66-still-lost")
        tab("Journal")
        part("Days")
        tap("Close Friday")
        tap("did it")
        tap("kept my limits")
        tap("hard")
        tap("Yes, $49,950")
        write("stop sooner", into = "Next time")
        tap("That’s it")
        hold()
        tab("Today")
        says("The day is closed.")
        tab("Journal")
        part("Trades")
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
        tab("Journal")
        tap("Log a trade")
        tap("lost money")
        type("100")
        tap("I lost $100")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap("my money back")
        says("I was down \$370")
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
        tab("Journal")
        part("Days")
        tapStarting("This week")
        says("3 of 5 days")
    }

    /** The walk goes by the clock, so closing the app or locking the phone doesn't stop it. */
    @Test
    fun theWalkKeepsGoingWhileTheAppIsClosed() = on {
        launch("-demo", "-signed")
        lose("50", want = "my next setup")
        lose("40", want = "my next setup")
        says("minutes")
        quit()
        launch("-keep", at = "2027-01-01T15:14:00Z")
        saysLike("[5-9] minutes .* seconds left")
        shot("64-walk-later")
        quit()
        launch("-keep", at = "2027-01-01T15:30:00Z")
        says("15 minutes.")
        shot("65-walk-over")
        tap("Back to my plan")
        says("$210")
    }
}

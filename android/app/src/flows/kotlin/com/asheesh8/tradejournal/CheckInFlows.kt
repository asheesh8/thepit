package com.asheesh8.tradejournal

import com.asheesh8.tradejournal.rules.sentence
import kotlinx.coroutines.launch
import org.junit.Test

/** The morning, start to finish. Runs on a computer and on Android phones. */
abstract class CheckInFlows {
    abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    @Test
    fun wholeCheckIn() = on {
        launch("-yesterday")
        offers("5 to 6 hours")
        shot("01-sleep")
        tap("5 to 6 hours")
        offers("tired")
        shot("02-state")
        tap("tired")
        offers("I want to make back a loss")
        shot("03-pushing")
        tap("I want to make back a loss")
        offers("I’ll come back later")
        shot("03b-loss-reply")
        tap("I’ll come back later")
        tap("Finish checking in")
        tap("I want to make back a loss")
        tap("Keep going anyway")
        offers("No")
        shot("04-argument")
        tap("Yes, and it’s not right yet")
        offers("I’ll do that first")
        shot("05-reply")
        tap("I’ll do that first")
        tap("Finish checking in")
        tap("Yes, and we made it right")
        offers("sober and well")
        shot("06-body")
        // Any bold word can be changed at any question: the first line is "I slept 5 to 6".
        tapSentence(0.55f)
        offers("under 5 hours")
        tap("5 to 6 hours")
        tap("sober and well")
        offers("a liquidity sweep")
        shot("07-setup")
        tap("a liquidity sweep")
        offers("Asia high")
        shot("08-level")
        tap("Entry off the 5-minute. Change")
        tap("1-minute")
        tap("Entry off the 1-minute. Change")
        tap("5-minute")
        tap("Asia high")
        offers("Yes, $700 left")
        shot("09-room")
        tap("Yes, $700 left")
        offers("Stop at $300 or 2 trades")
        shot("10-stop")
        tap("Stop at $300 or 2 trades")
        offers("I walk away for 15 minutes")
        shot("11-promise")
        tap("I walk away for 15 minutes")
        offers("Change something")
        check(sentence.endsWith("If I lose two in a row, I walk away for 15 minutes."), sentence)

        // Change one answer, come straight back, and change it back again.
        tap("Change something")
        shot("12b-change")
        tap("State")
        tap("calm")
        offers("Change something")
        check("I’m calm." in sentence, sentence)
        tap("Change something")
        tap("State")
        tap("tired")
        offers("Change something")
        check("I’m tired." in sentence, sentence)
        shot("12-read-back")
        val readBack = sentence

        // Letting go early does not sign.
        hold(400)
        check(!sees("Start the day"), "Signed by a short press")
        offers("Can’t hold? Tap here to sign")
        hold(700) { shot("12c-holding") }
        check(!sees("Start the day"), "Signed by a short press")
        hold()
        offers("Start the day")
        same(readBack, sentence)
        shot("13-signed")
        tap("Start the day")
        offers("Lost")
    }

    /** Back goes one question back, never signs, and never loses an answer that was kept. */
    @Test
    fun backGoesOneQuestionBack() = on {
        launch("-yesterday")
        tap("5 to 6 hours")
        tap("tired")
        tap("I’m bored")
        offers("No")
        back()
        offers("I’m bored")
        back()
        offers("calm")
        back()
        offers("under 5 hours")
        tap("under 5 hours")
        offers("No")
        check(sentence.startsWith("I slept under 5 hours. I’m tired. I’m bored."), sentence)
        tap("Yes, and it’s not right yet")
        offers("I’ll do that first")
        back()
        offers("Yes, and we made it right")
        tap("No")
        tap("sober and well")
        tapSentence(0.55f)
        offers("under 5 hours")
        back()
        offers("a liquidity sweep")
        quit()
        launch("-keep")
        offers("a liquidity sweep")
    }

    @Test
    fun gymQuestionWhenChosen() = on {
        launch("-yesterday", "-gym")
        tap("6 to 7 hours")
        tap("sharp")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        offers("I’m going after")
        shot("15-gym")
        tap("I’m going after")
        offers("a liquidity sweep")
        check("I’m going to the gym after I trade." in sentence, sentence)
    }

    @Test
    fun quittingHalfwayKeepsAnswers() = on {
        launch("-yesterday")
        tap("under 5 hours")
        tap("anxious")
        offers("I’m bored")
        quit()
        launch("-keep")
        offers("I’m bored")
        check(sentence.startsWith("I slept under 5 hours. I’m anxious."), sentence)
    }

    /** The largest text size. */
    @Test
    fun largeText() =
        on(largeText = true) {
            launch("-yesterday")
            offers("5 to 6 hours")
            shot("30-large-sleep")
            tap("5 to 6 hours")
            tap("tired")
            tap("I’m scared of missing out")
            tap("Yes, and it’s not right yet")
            offers("I’ll do that first")
            shot("30-large-reply")
            tap("Keep going anyway")
            tap("hungover or drinking")
            offers("I’ll sit out today")
            shot("30-large-body-reply")
            tap("Keep going anyway")
            offers("a failed breakout")
            shot("30-large-setup")
            tap("a failed breakout")
            offers("New York high")
            shot("30-large-level")
            tap("New York high")
            offers("Yes, $700 left")
            shot("30-large-room")
            tap("Yes, $700 left")
            offers("Stop at $300 or 2 trades")
            shot("30-large-stop")
            tap("Stop at $300 or 2 trades")
            tap("I walk away for 15 minutes")
            offers("Change something")
            shot("30-large-read-back")
        }

    @Test
    fun firstDayWithNoAccount() = on {
        launch()
        tap("7 hours or more")
        tap("calm")
        tap("Nothing is pushing me")
        tap("No")
        tap("sober and well")
        tap("a 4-hour gap")
        cannot("Continue")
        shot("20-first-account")
        write("Apex 50K", into = "Account name")
        write("1250", into = "Dollars left")
        shot("21-typing")
        tap("$1,250 left")
        offers("Type most you can lose, now $0")
        cannot("Continue")
        shot("22-empty-stop")
        tapTag("plus most trades")
        tapTag("type most you can lose")
        write("275", into = "Most you can lose")
        shot("22b-typing-stop")
        tap("Stop at $275 or 1 trade")
        // One trade a day leaves no second loss to plan for.
        offers("Change something")
        check(sentence.endsWith("Apex 50K has $1,250 left. I stop at $275 or 1 trade."), sentence)
    }

    @Test
    fun notTradingEndsShort() = on {
        launch()
        tap("under 5 hours")
        tap("tired")
        tap("I’m bored")
        tap("No")
        tap("sick")
        offers("I’ll sit out today")
        shot("16-body-reply")
        tap("I’ll sit out today")
        offers("Change something")
        same(
            "I slept under 5 hours. I’m tired. I’m bored. I argued with no one. I’m sick. I’m not trading today.",
            sentence,
        )
        shot("23-not-trading")
        tap("Can’t hold? Tap here to sign")
        tap("Done")
        offers("Close the day")
        tap("My plan, not trading today")
        says("Wait for")
    }
}

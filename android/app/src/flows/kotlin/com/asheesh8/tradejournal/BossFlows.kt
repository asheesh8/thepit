package com.asheesh8.tradejournal

import org.junit.Test

/**
 * Asking Pit Boss about a trade and a day, and turning it off again. Its answers here are written
 * by hand.
 */
abstract class BossFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    private fun Stage.launchSignedIn(vararg more: String) =
        launch("-demo", "-signed", "-server", "-in", *more)

    private val chased =
        "I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup."

    /** Logs a trade that wasn't in the plan, and opens it. */
    private fun Stage.chase() {
        tap("Lost")
        type("100")
        for (answer in
            listOf(
                "I lost $100",
                "short",
                "MNQ",
                "not in my plan",
                "chased it",
                "my next setup",
            )) tap(answer)
        openChasedTrade()
    }

    private fun Stage.openChasedTrade() {
        tab("Journal")
        part("Trades")
        tap(chased)
    }

    private fun Stage.askAndSend() {
        tap("Ask Pit Boss")
        tap("I agree, show me the words")
        tap("Send these words")
    }

    @Test
    fun aTrade() = on {
        launchSignedIn()
        chase()
        shot("970-trade")
        tap("Ask Pit Boss")
        says("Claude, an AI made by Anthropic")
        shot("971-agree")
        tap("I agree, show me the words")
        says("I said I’d wait for a sweep of Asia high")
        shot("972-everything-it-gets")
        tap("Send these words")
        says("You had a plan.")
        says("An AI wrote this")
        shot("974-reply")
        night(true)
        shot("974n-reply-night")
        night(false)
        readTheReasons()
        changeTheTradeAndAskAgain()
    }

    private fun Stage.readTheReasons() {
        tap("What happened")
        says("This trade had neither.")
        shot("974b-what-happened")
        goBack()
        tap("What you did right")
        says("You logged it straight away")
        goBack()
        tap("More")
        shot("974c-more")
        tap("What it read")
        says("I said I’d wait for a sweep of Asia high")
        shot("975-what-it-read")
        goBack()
    }

    private fun Stage.changeTheTradeAndAskAgain() {
        goBack()
        tap("What Pit Boss said")
        says("You had a plan.")
        gone("Ask again")
        goBack()
        tap("Note, chart and more")
        tap("Note, Add")
        write("fomo", into = "What do you want to remember?")
        tap("Keep the note")
        goBack()
        tap("What Pit Boss said")
        says("I’ve changed this trade since Pit Boss read it.")
        shot("976-changed")
        tap("Ask again")
        says("fomo")
    }

    @Test
    fun aDayAndTheWayOut() = on {
        launchSignedIn()
        chase()
        goBack()
        tab("Journal")
        part("Days")
        tapStarting("This week")
        tapStarting("Wednesday")
        says("What I did")
        shot("977-day")
        tap("Ask Pit Boss")
        tap("I agree, show me the words")
        shot("978-day-words")
        says("I traded")
        tap("Send these words")
        says("You had a plan.")
        repeat(3) { goBack() }
        tap("My page")
        tap("Settings")
        tap("Pit Boss")
        shot("979-settings")
        tap("Turn it off and delete its answers")
        says("Pit Boss is off.")
        repeat(3) { goBack() }
        openChasedTrade()
        offers("Ask Pit Boss")
    }

    @Test
    fun deletingAnAnswer() = on {
        launchSignedIn()
        chase()
        askAndSend()
        says("You had a plan.")
        tap("More")
        tap("Delete this answer")
        tap("Delete it")
        offers("Ask Pit Boss")
    }

    @Test
    fun signedOut() = on {
        launch("-demo", "-signed", "-server")
        chase()
        tap("Ask Pit Boss")
        says("needs my ThePit account.")
        shot("980-signed-out")
        tap("Sign in")
        goBack()
        says("needs my ThePit account.")
    }

    @Test
    fun doneForToday() = on {
        launchSignedIn("-boss-done")
        chase()
        askAndSend()
        says("done for today")
        cannot("Done for today")
        shot("981-done-for-today")
    }

    /** Someone who needs help gets words and people to call, and no critique. */
    @Test
    fun someoneWhoNeedsHelp() = on {
        launchSignedIn("-boss-help")
        chase()
        askAndSend()
        says("This matters more")
        gone("What happened")
        gone("Ask again")
        shot("982-help")
        open("Call or text 988")
        offers("Call")
        offers("Text")
        shot("982b-help-call")
    }

    @Test
    fun withoutAServerThereIsNobodyToAsk() = on {
        launch("-demo", "-signed")
        chase()
        gone("Ask Pit Boss")
    }

    @Test
    fun largeText() =
        on(largeText = true) {
            launchSignedIn()
            chase()
            tap("Ask Pit Boss")
            shot("98c-large-agree")
            tap("I agree, show me the words")
            tap("Send these words")
            says("You had a plan.")
            shot("98c-large-reply")
        }
}

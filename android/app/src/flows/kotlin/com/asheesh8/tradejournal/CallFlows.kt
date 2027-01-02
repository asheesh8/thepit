package com.asheesh8.tradejournal

import org.junit.Test

/** Calls with made-up people, whose phones are inside this one. */
abstract class CallFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    @Test
    fun callingFromAChat() = on {
        launch("-demo", "-signed", "-floor", "-message")
        offers("Call marcus")
        shot("230-chat")
        tap("Call marcus")
        says("Calling")
        shot("231-calling")
        says("On a call")
        tap("Mute, off")
        offers("Mute, on")
        shot("232-talking")
        tap("More")
        offers("Notes")
        shot("233-more")
        tap("Notes")
        write("wait for the sweep", into = "Call notes")
        shot("234-notes")
        goBack()
        tap("Keep using the app")
        says("On a call with marcus")
        says("I started a call")
        shot("235-strip")
        tapTag("call strip")
        tap("Hang up")
        says("Call over")
        says("wait for the sweep")
        shot("236-call-over")
        tap("Send it to the chat")
        says("My notes from the call")
        shot("237-notes-in-chat")
    }

    @Test
    fun someoneCallsMe() = on {
        launch("-demo", "-signed", "-floor", "-ringing")
        says("is calling.")
        shot("238-ringing")
        tap("Answer")
        says("On a call")
        tap("Keep using the app")
        says("left to lose today")
        shot("239-strip-today")
        tab("Journal")
        says("On a call with marcus")
        shot("240-strip-journal")
    }

    @Test
    fun notNow() = on {
        launch("-demo", "-signed", "-floor", "-ringing")
        tap("Not now")
        gone("is calling")
        offers("My page")
    }

    @Test
    fun nobodyAnswers() = on {
        launch("-demo", "-signed", "-floor", "-silent", "-message")
        tap("Call marcus")
        says("didn’t answer.")
        shot("241-no-answer")
        tap("Message")
        says("ok I’m holding you to that")
        gone("didn’t answer")
    }

    @Test
    fun aGroup() = on {
        launch("-demo", "-signed", "-floor", "-group", "-camera")
        says("4 people")
        offers("Camera, on")
        says("me, camera on")
        shot("242-group")
    }

    @Test
    fun someoneShowsAChart() = on {
        launch("-demo", "-signed", "-floor", "-talking", "-chart", "-camera")
        says("Showing a screen")
        says("Their screen")
        says("My camera")
        shot("243-chart")
        tap("More")
        tap("Show my screen")
        says("They can see my whole screen. My balance too, if I open it.")
        says("We’re both showing a screen")
        shot("251-showing-my-screen")
        tap("Stop showing my screen")
        gone("They can see my whole screen. My balance too, if I open it.")
        tap("Keep using the app")
        // A small phone has no room for it on Today, and then it stays away.
        says("left to lose today")
        shot("249-small-picture")
        tab("Journal")
        offers("Their screen")
        shot("250-small-picture-journal")
        tap("Their screen")
        offers("Keep using the app")
    }

    @Test
    fun theSmallPictureHidesNoResults() = on {
        launch("-demo", "-signed", "-floor", "-talking", "-chart")
        tap("Keep using the app")
        tab("Journal")
        offers("Their screen")
        val start = placeOf("Their screen")
        check(start.bottom <= placeOf("Log a trade").top, "It covers the button")
        check(start.height < 100, "It is too large for a list")

        dragUp("Their screen", by = 200f)
        val moved = placeOf("Their screen")
        check(moved.bottom < start.bottom, "It didn't move")
        tap("Their screen")
        tap("Keep using the app")
        offers("Their screen")
        same(moved, placeOf("Their screen"))
        tab("Accounts")
        same(moved, placeOf("Their screen"))
    }

    @Test
    fun notesWeShare() = on {
        launch("-demo", "-signed", "-floor")
        tab("Chats")
        open("NY open crew")
        offers("Call NY open crew")
        shot("244-group-chat")
        tap("Notes we share")
        says("Everyone in the group")
        cannot("Save it for everyone")
        shot("245-shared-notes")
        write("London high 21,262.", into = "Notes we share")
        goBack()
        says("Leave without saving?")
        tap("Never mind")
        tap("Save it for everyone")
        says("Saved.")
        goBack()
        offers("Call NY open crew")
    }

    @Test
    fun theLargestText() =
        on(largeText = true) {
            launch("-demo", "-signed", "-floor", "-ringing")
            says("is calling.")
            shot("246-large-ringing")
            tap("Answer")
            says("On a call")
            shot("247-large-talking")
            tap("Keep using the app")
            shot("248-large-strip")
        }

    @Test
    fun night() = on {
        night(true)
        try {
            launch("-demo", "-signed", "-floor", "-talking")
            says("On a call")
            shot("N12-talking")
            tap("Keep using the app")
            shot("N13-strip")
            quit()
        } finally {
            night(false)
        }
    }
}

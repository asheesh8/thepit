package com.asheesh8.tradejournal

import org.junit.Test

/** Notices, what can interrupt me, and the reminder to close the day. */
abstract class NoticeFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    // A Wednesday, because New York is closed on the day the other samples use.
    private val wednesday = "2027-01-13T15:00:00Z"

    @Test
    fun whatOthersDidWaitsUnderTheBell() = on {
        launch("-demo", "-signed", "-floor")
        offers("Notices, something new")
        shot("210-bell")
        tap("Notices, something new")
        says("New")
        says("and 2 others gave my")
        says("started following me")
        shot("211-notices")
        open("Clean. You waited for it.")
        shot("212-the-trade")
        goBack()
        // Looked at once, so nothing is new any more.
        offers("Notices")
        tap("Notices")
        says("Earlier")
        gone("New")
        shot("213-earlier")
    }

    @Test
    fun nothingYet() = on {
        launch("-demo", "-signed", "-floor", "-nobody")
        tap("Notices")
        says("it waits here")
        shot("214-no-notices")
    }

    @Test
    fun noConnection() = on {
        launch("-demo", "-signed", "-floor", "-notices-fail")
        tap("Notices")
        says("Is there a connection?")
        shot("215-notices-fail")
        tap("Try again")
        says("started following me")
    }

    @Test
    fun choosingWhatInterrupts() = on {
        launch("-demo", "-signed", "-floor")
        tap("My page")
        tap("Settings")
        tap("What can interrupt me")
        offers("Calls, on. Rings like a phone call.")
        shot("216-interruptions")
        tapStarting("Group chats, off")
        tapStarting("Calls, on")
        tapStarting("Close the day, off")
        offers("Group chats, on. Every message in my groups.")
        offers("Calls, off. Rings like a phone call.")
        shot("217-interruptions-changed")
        goBack()
        tap("What can interrupt me")
        offers("Group chats, on. Every message in my groups.")
    }

    @Test
    fun remindingToCloseTheDay() = on {
        launch("-demo", "-signed", at = wednesday)
        check(Samples.reminderTimes.isEmpty(), "Reminds without being asked")
        tap("My page")
        tap("Settings")
        tap("What can interrupt me")
        gone("Direct messages")
        shot("218-interruptions-signed-out")
        tapStarting("Close the day, off")
        offers("Close the day, on. 4:15 PM New York, if it’s still open.")
        same(5, Samples.reminderTimes.size)
        same("2027-01-13T21:15:00Z", "${Samples.reminderTimes.first()}")

        goBack()
        goBack()
        goBack()
        tab("Journal")
        part("Days")
        tap("Close Wednesday")
        tap("did it")
        tap("didn’t trade")
        tap("never came")
        write("wait for it", into = "Next time")
        tap("That’s it")
        hold()
        // Today is closed, so the first one is tomorrow.
        same("2027-01-14T21:15:00Z", "${Samples.reminderTimes.first()}")
    }

    @Test
    fun theLargestText() =
        on(largeText = true) {
            launch("-demo", "-signed", "-floor")
            shot("219-large-bell")
            tap("Notices, something new")
            says("started following me")
            shot("220-large-notices")
            tap("What can interrupt me")
            offers("Calls, on. Rings like a phone call.")
            shot("221-large-interruptions")
        }

    @Test
    fun night() = on {
        night(true)
        try {
            launch("-demo", "-signed", "-floor")
            tap("Notices, something new")
            says("started following me")
            shot("N10-notices")
            tap("What can interrupt me")
            offers("Calls, on. Rings like a phone call.")
            shot("N11-interruptions")
            quit()
        } finally {
            night(false)
        }
    }

    @Test
    fun aMessageOpensItsChat() = on {
        launch("-demo", "-signed", "-floor", "-message")
        says("ok I’m holding you to that")
        shot("222-chat-from-message")
        goBack()
        says("NY open crew")
    }
}

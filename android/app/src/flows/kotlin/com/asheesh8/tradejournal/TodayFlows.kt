package com.asheesh8.tradejournal

import org.junit.Test

/** Today after New York has closed, with trades left. */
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
}

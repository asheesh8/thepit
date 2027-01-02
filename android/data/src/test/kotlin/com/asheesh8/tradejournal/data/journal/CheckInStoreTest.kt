package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.Level
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.TradingDay
import java.io.File
import java.time.Instant
import kotlin.io.path.createTempDirectory
import kotlin.test.*

/** Check-ins are kept in a file, one for each trading day. */
class CheckInStoreTest {
    private fun day(text: String) = TradingDay.at(Instant.parse(text))

    private fun full() =
        CheckIn(
                day("2027-01-01T13:53:00Z"),
                sleep = Sleep.FiveToSix,
                mood = Mood.Tired,
                push = Push.Loss,
                keptGoingAfterLoss = true,
            )
            .answer(Argument.MadeRight)
            .copy(body = Body.Fine)
            .answer(Account("Topstep 50K", 700))
            .copy(stop = Stop(300, 2))
            .answer(Setup.Sweep)
            .copy(level = Level.AsiaHigh, promise = Promise.WalkAway)

    private fun file() = File(createTempDirectory().toFile(), "check-ins.json")

    @Test
    fun aDayOffDoesNotReplaceTheLastPlan() {
        val store = CheckInStore(file())
        store.sign(full())
        store.sign(CheckIn(day("2027-01-04T15:00:00Z")).answer(Setup.None))
        assertEquals(full(), store.previousPlan(day("2027-01-05T15:00:00Z")))
    }

    @Test
    fun storeDropsAnOldDraftAndKeepsTheLastSigned() {
        val file = file()
        var c = full()
        CheckInStore(file).keep(c)
        assertEquals(c, CheckInStore(file).today(c.day))
        c = c.copy(signedAt = Instant.parse("2027-01-01T13:53:00Z"))
        CheckInStore(file).sign(c)
        val later = day("2027-01-04T15:00:00Z")
        val store = CheckInStore(file)
        assertNull(store.today(later).sleep)
        assertEquals(c, store.previous(later))
        assertEquals(700, store.accounts.first().room)
        val next = CheckIn(later, sleep = Sleep.Under5, signedAt = Clock.now)
        store.sign(next)
        assertEquals(listOf(c, next), CheckInStore(file).signed)
    }

    @Test
    fun changingTheHabitKeepsTheRestOfTheDraft() {
        val store = CheckInStore(file())
        val c = full()
        store.keep(c)
        store.habit = Habit.Walk
        assertEquals(Step.Habit, store.today(c.day).nextStep)
        assertEquals(c.promise, store.today(c.day).promise)
        store.habit = null
        assertEquals(c, store.today(c.day))
    }

    @Test
    fun unreadableDataIsSetAside() {
        val file = file()
        file.writeText("not a check-in")
        CheckInStore(file).keep(full())
        assertEquals("not a check-in", file.parentFile.listFiles()!!.single { "unread" in it.name }.readText())
        assertEquals(full(), CheckInStore(file).today(full().day))
    }
}

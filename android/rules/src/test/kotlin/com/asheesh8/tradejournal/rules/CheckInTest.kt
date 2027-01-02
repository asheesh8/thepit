package com.asheesh8.tradejournal.rules

import java.io.File
import java.time.Instant
import kotlin.io.path.createTempDirectory
import kotlin.test.*

/** The iPhone app's check-in tests, in Kotlin. */
class CheckInTest {
    private fun day(text: String) = TradingDay.at(Instant.parse(text))

    private fun full() =
        CheckIn(
                day("2027-01-01T13:53:00Z"),
                sleep = Sleep.fiveToSix,
                mood = Mood.tired,
                push = Push.loss,
                keptGoingAfterLoss = true,
            )
            .answer(Argument.madeRight)
            .copy(body = Body.fine)
            .answer(Account("Topstep 50K", 700))
            .copy(stop = Stop(300, 2))
            .answer(Setup.sweep)
            .copy(level = Level.asiaHigh, promise = Promise.walkAway)

    private fun file() = File(createTempDirectory().toFile(), "check-ins.json")

    @Test
    fun tradingDayTurnsOverAtSixInNewYork() {
        assertEquals("Tuesday", day("2027-01-05T22:59:00Z").name)
        assertEquals("Wednesday", day("2027-01-05T23:00:00Z").name)
        assertEquals("Monday", day("2027-01-08T23:30:00Z").name)
        assertEquals(day("2027-01-11T15:00:00Z"), day("2027-01-10T17:00:00Z"))
        // New York is an hour closer to London's clock in July.
        assertEquals("Tuesday", day("2027-07-06T21:59:00Z").name)
        assertEquals("Wednesday", day("2027-07-06T22:00:00Z").name)
    }

    @Test
    fun dayBefore() {
        val friday = day("2027-01-08T15:00:00Z")
        assertTrue(day("2027-01-07T15:00:00Z").isDayBefore(friday))
        assertFalse(friday.isDayBefore(day("2027-01-11T15:00:00Z")))
        assertEquals(listOf("Jan 4", "Jan 5", "Jan 6", "Jan 7", "Jan 8"), friday.week.map { it.short })
        assertEquals(friday, day("2027-01-11T15:00:00Z").previous)
    }

    @Test
    fun wholeSentence() {
        assertEquals(
            "I slept 5 to 6 hours. I’m tired. I want to make back a loss. I argued with someone and made it right. I’m sober and well. I’m waiting for a sweep of Asia high, then a 5-minute entry. Topstep 50K has $700 left. I stop at $300 or 2 trades. If I lose two in a row, I walk away for 15 minutes.",
            full().plainText,
        )
        assertNull(full().nextStep)
    }

    @Test
    fun notTradingSkipsTheMoney() {
        val c = full().copy(account = null, stop = null, promise = null).answer(Setup.none)
        assertNull(c.nextStep)
        assertTrue(c.plainText.endsWith("I’m sober and well. I’m not trading today."))
    }

    @Test
    fun notSoberOrWellIsAnsweredBack() {
        for (body in listOf(Body.drinking, Body.high, Body.sick)) {
            val c = full().answer(body)
            assertEquals(Step.body, c.nextStep)
            assertNull(c.copy(keptGoingAfterBody = true).nextStep)
        }
        val c =
            CheckIn(
                    TradingDay.at(),
                    sleep = Sleep.under5,
                    mood = Mood.tired,
                    push = Push.nothing,
                    argument = Argument.no,
                )
                .answer(Body.sick)
                .sitOut()
        assertNull(c.nextStep)
        assertTrue(c.plainText.endsWith("I’m sick. I’m not trading today."))
    }

    @Test
    fun oneTradeADaySkipsThePromise() {
        val c = full().copy(promise = null)
        assertEquals(Step.promise, c.nextStep)
        assertNull(c.copy(stop = Stop(300, 1)).nextStep)
    }

    @Test
    fun aDayOffDoesNotReplaceTheLastPlan() {
        val store = CheckInStore(file())
        store.sign(full())
        store.sign(CheckIn(day("2027-01-04T15:00:00Z")).answer(Setup.none))
        assertEquals(full(), store.previousPlan(day("2027-01-05T15:00:00Z")))
    }

    @Test
    fun setupWithoutALevel() {
        val c = full().answer(Setup.fourHourGap)
        assertNull(c.nextStep)
        assertTrue("I’m waiting for a 4-hour gap, then a 5-minute entry." in c.plainText)
        assertEquals(Step.level, c.answer(Setup.failedBreakout).nextStep)
    }

    @Test
    fun unsettledArgumentIsAskedUntilTheyKeepGoing() {
        val c = full().answer(Argument.notRight)
        assertEquals(Step.argument, c.nextStep)
        assertNull(c.copy(keptGoing = true).nextStep)
    }

    @Test
    fun wantingToMakeBackALossIsAnsweredBack() {
        val c = full().answer(Push.loss)
        assertEquals(Step.push, c.nextStep)
        assertTrue("I want to make back a loss." in c.plainText)
        assertNull(c.copy(keptGoingAfterLoss = true).nextStep)
        assertNull(c.answer(Push.bored).nextStep)
    }

    @Test
    fun paragraphsNeverChangeTheWords() {
        val three = full().sentence(paragraphs = true)
        assertEquals(full().plainText, three.spoken)
        assertEquals(listOf("I’m waiting for", "Topstep 50K has"), three.filter { it.startsParagraph }.map { it.text })
    }

    @Test fun lessRoomAsksForTheStopAgain() = assertEquals(Step.stop, full().answer(Account("Apex", 200)).nextStep)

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
        val next = CheckIn(later, sleep = Sleep.under5, signedAt = Clock.now)
        store.sign(next)
        assertEquals(listOf(c, next), CheckInStore(file).signed)
    }

    @Test
    fun habitIsAskedOnlyWhenChosen() {
        var c = full()
        assertFalse(Step.habit in c.steps)
        c = c.copy(habit = Habit.gym)
        assertEquals(Step.habit, c.nextStep)
        c = c.copy(habitAnswer = HabitAnswer.later)
        assertNull(c.nextStep)
        assertTrue("I’m going to the gym after I trade." in c.plainText)
    }

    @Test
    fun changingTheHabitKeepsTheRestOfTheDraft() {
        val store = CheckInStore(file())
        val c = full()
        store.keep(c)
        store.habit = Habit.walk
        assertEquals(Step.habit, store.today(c.day).nextStep)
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

package com.asheesh8.tradejournal.rules

import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Sessions and news dates. The same days the iPhone's tests use. */
class MarketTest {
    private fun at(text: String) = Instant.parse(text)

    private fun day(text: String) = TradingDay.at(at(text))

    @Test
    fun londonInWinterAndSummer() {
        assertEquals(at("2027-01-05T08:00:00Z"), Session.London.hours(day("2027-01-05T12:00:00Z"))?.opens)
        assertEquals(at("2027-07-06T07:00:00Z"), Session.London.hours(day("2027-07-06T12:00:00Z"))?.opens)
    }

    /** New York changes its clocks on March 14 and London on March 28. */
    @Test
    fun theWeeksWhenOnlyOneSideHasChanged() {
        assertEquals(at("2027-03-18T08:00:00Z"), Session.London.hours(day("2027-03-18T12:00:00Z"))?.opens)
        assertEquals(at("2027-03-12T14:30:00Z"), Session.NewYork.hours(day("2027-03-12T12:00:00Z"))?.opens)
        assertEquals(at("2027-03-18T13:30:00Z"), Session.NewYork.hours(day("2027-03-18T12:00:00Z"))?.opens)
    }

    @Test
    fun asiaBelongsToTheFuturesDayItLeadsInto() {
        val monday = day("2027-01-18T15:00:00Z")
        val hours = Session.Asia.hours(monday)!!
        assertEquals(Session.Hours(at("2027-01-18T00:00:00Z"), at("2027-01-18T06:30:00Z")), hours)
        assertEquals(monday, TradingDay.at(hours.opens))
        assertEquals(at("2027-01-17T23:00:00Z"), monday.opens)
    }

    @Test
    fun holidaysAndShortDays() {
        assertNull(Session.NewYork.hours(day("2027-01-18T15:00:00Z")))
        assertTrue(Session.London.isOpen(at("2027-01-18T15:00:00Z")) != null)
        assertNull(Session.London.hours(day("2027-03-29T15:00:00Z")))
        assertEquals(at("2027-11-26T18:00:00Z"), Session.NewYork.isOpen(at("2027-11-26T16:00:00Z"))?.closes)
        for (session in Session.entries) assertNull(session.isOpen(at("2027-01-16T15:00:00Z")), "Saturday")
    }

    @Test
    fun theSessionATradeWasTakenIn() {
        fun session(text: String) =
            Trade(
                    at = at(text),
                    day = day(text),
                    result = 1,
                    side = Side.Long,
                    market = "MNQ",
                    account = null,
                    inPlan = true,
                )
                .session
        assertEquals(Session.Asia, session("2027-01-05T02:00:00Z"))
        assertEquals(Session.London, session("2027-01-05T09:00:00Z"))
        // Both are open. New York opened last.
        assertEquals(Session.NewYork, session("2027-01-05T15:07:00Z"))
        assertNull(session("2027-01-05T22:00:00Z"))
    }

    @Test
    fun newsGoesFirstWhenItIsClose() {
        fun soon(text: String) = Release.soon(day(text), at(text))?.kind
        assertNull(soon("2027-01-13T12:20:00Z"))
        assertEquals(Release.Kind.Cpi, soon("2027-01-13T13:05:00Z"))
        assertEquals(Release.Kind.Cpi, soon("2027-01-13T13:29:59Z"))
        assertNull(soon("2027-01-13T13:30:00Z"), "Once it’s out there is nothing to wait for")
        assertEquals(Release.Kind.FedTalk, soon("2027-01-27T19:05:00Z"))
        assertNull(soon("2027-01-15T13:05:00Z"), "Retail sales isn’t a big one")
    }

    @Test
    fun releaseDates() {
        for (release in Release.all) assertTrue(
            release.at.atZone(ZoneId.of("America/New_York")).dayOfWeek.value <= 5,
            "$release",
        )
        assertEquals(7, Release.all.count { it.kind == Release.Kind.Fed })
        assertEquals(at("2027-01-08T13:30:00Z"), Release.all.first { it.kind == Release.Kind.Jobs }.at)
        assertEquals(
            at("2027-07-14T12:30:00Z"),
            Release.all.first { it.kind == Release.Kind.Cpi && it.at > at("2027-07-01T00:00:00Z") }.at,
        )
        // They come out together, and the bigger one is first.
        assertEquals(
            listOf(Release.Kind.Pce, Release.Kind.Gdp),
            Release.on(day("2027-01-28T15:00:00Z")).map { it.kind },
        )
    }

    /** Past the end of the lists, the app must not call a day quiet. */
    @Test
    fun itSaysWhenItDoesNotKnow() {
        assertTrue(Release.knows(day("2027-12-22T15:00:00Z")))
        assertFalse(Release.knows(day("2027-12-23T15:00:00Z")))
        assertFalse(Release.knows(day("2028-01-10T15:00:00Z")))
    }

    @Test
    fun howLong() {
        assertEquals("1 minute", wait(at("2027-01-05T15:00:00Z"), at("2027-01-05T15:00:20Z")))
        assertEquals("1 hour 22 minutes", wait(at("2027-01-05T15:07:30Z"), at("2027-01-05T16:29:00Z")))
        assertEquals("2 hours", wait(at("2027-01-05T15:00:00Z"), at("2027-01-05T17:00:00Z")))
    }

    /** The slip on Today can be seen over a shoulder, so how they slept and felt isn't on it. */
    @Test
    fun theSlipLeavesOutHowTheyFeel() {
        val signed =
            CheckIn(
                day("2027-01-05T15:00:00Z"),
                sleep = Sleep.FiveToSix,
                mood = Mood.Calm,
                push = Push.Nothing,
                argument = Argument.No,
                body = Body.Fine,
                stop = Stop(300, 3),
                setup = Setup.Sweep,
                level = Level.AsiaHigh,
                promise = Promise.WalkAway,
            )
        assertEquals(listOf("Wait for", "Get in", "Stop", "Two losses"), signed.promised.map { it.first })
        assertEquals("a sweep of Asia high", signed.promised[0].second)
        assertTrue(signed.answers.map { it.first }.containsAll(listOf("Slept", "I feel", "Body")))
        assertEquals(signed.promised.toSet(), signed.answers.toSet() intersect signed.promised.toSet())
    }
}

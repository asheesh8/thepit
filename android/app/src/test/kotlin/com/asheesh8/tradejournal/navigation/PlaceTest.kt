package com.asheesh8.tradejournal.navigation

import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.TradingDay
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The trader comes back to the page they were on, also after an update. */
class PlaceTest {
    private val day = TradingDay.at()

    @Test
    fun whatIsWrittenReadsBackTheSame() {
        val place =
            Place(
                Tab.Journal,
                Page.OneTrade("a"),
                day,
                day.previous,
                JournalPart.Strategies,
                listOf(Page.Tabs, Page.Me),
                TradeFilter(account = "b"),
            )
        assertEquals(place, Place.read(place.write()))
    }

    /** The first version wrote a tab, a page and two days, and its pages were in another folder. */
    @Test
    fun whatTheFirstVersionWroteStillReads() {
        val friday = """{"year":2027,"month":1,"day":1,"weekday":6}"""
        val page = """{"type":"com.asheesh8.tradejournal.Page.OneTrade","id":"a"}"""
        assertEquals(
            Place(Tab.Journal, Page.OneTrade("a"), TradingDay(2027, 1, 1, 6), earlier = null),
            Place.read("""{"tab":"Journal","page":$page,"day":$friday,"earlier":null}"""),
        )
    }

    @Test
    fun aQuestionToPitBossFromAnOlderVersionStillReads() {
        val place = Place(Tab.Today, Page.Boss(BossSubject.OneTrade("a")), day, null)
        val old =
            place
                .write()
                .replace("tradejournal.navigation.Page.", "tradejournal.Page.")
                .replace("tradejournal.data.pitboss.", "tradejournal.rules.")
        assertEquals(place, Place.read(old))
    }

    @Test fun nonsenseIsLeftAlone() = assertNull(Place.read("not a place"))
}

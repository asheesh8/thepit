package com.asheesh8.tradejournal.rules

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import org.junit.Assume
import org.junit.Before

/** Notices against a real database. Left out when the throwaway server was started without them. */
class NoticesServerTest : LocalFloor() {
    @Before fun onlyWithNotices() = Assume.assumeTrue(System.getenv("NOTICES") == "yes")

    private suspend fun linesOf(trader: Trader) =
        trader.floor.notices.loadNotices().groupIntoLines().map {
            it.notice.name.substringBefore('_') + " " + it.deed
        }

    @Test
    fun whatOthersDidWaitsForMe() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val trade = ann.log(-120)
        ann.floor.share(trade.id, true)
        assertEquals(emptyList(), linesOf(ann))

        bo.floor.follow(ann.id, true)
        val shared = FloorItem.Ref(FloorItem.Kind.trade, trade.id)
        bo.floor.reply(shared, "Good stop.")
        val expected = setOf("bo started following me", "bo wrote on my MNQ trade")
        assertEquals(expected, linesOf(ann).toSet())
        val written = ann.floor.notices.loadNotices().first { it.kind == Notice.Kind.Comment }
        assertEquals("Good stop.", written.words)
        assertTrue(written.subject?.id.equals(trade.id, ignoreCase = true))
        assertEquals(emptyList(), linesOf(bo), "Nobody hears about what they did themselves")

        ann.floor.block(bo.id, true)
        assertEquals(emptyList(), linesOf(ann), "A block takes them away")
    }

    @Test
    fun theServerTakesTheChoices() = test {
        val ann = trader("ann")
        repeat(2) {
            ann.floor.notices.saveChoices(InterruptionChoices(calls = false, groups = true))
        }
    }
}

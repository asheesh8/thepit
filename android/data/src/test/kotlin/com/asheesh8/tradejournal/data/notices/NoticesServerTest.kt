package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.LocalFloor
import com.asheesh8.tradejournal.data.sync.Secret
import com.asheesh8.tradejournal.data.sync.Trader
import com.asheesh8.tradejournal.rules.json
import java.util.UUID
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.serialization.json.jsonArray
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
        val shared = FloorItem.Ref(FloorItem.Kind.Trade, trade.id)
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

    /** Google's line, which hands out one address. */
    private object Line : MessageLine {
        override fun open() {}

        override fun close() {}
    }

    private class Goodbyes : Secret<Goodbye> {
        var kept: Goodbye? = null

        override fun read() = kept

        override fun save(value: Goodbye?) = true.also { kept = value }
    }

    @Test
    fun theServerTakesAndForgetsThePhone() = test {
        val ann = trader("ann")
        val goodbyes = Goodbyes()
        val reach = PhoneReach(ann.phone.sync, Line, goodbyes, "com.example.app", isTest = true)
        // As long as Google's are.
        val address = UUID.randomUUID().toString().replace("-", "").take(22)
        reach.moveTo(address)
        assertEquals(1, countPhones(address))
        ann.phone.sync.signOut()
        assertEquals(0, countPhones(address))
        assertEquals(null, goodbyes.kept)
    }

    /** Nobody signed in may look this up, so it asks with the throwaway server's own key. */
    private fun countPhones(address: String): Int {
        val answer = call("rest/v1/devices?token=eq.$address", null, System.getenv("SERVICE"), "GET")
        return json.parseToJsonElement(answer).jsonArray.size
    }
}

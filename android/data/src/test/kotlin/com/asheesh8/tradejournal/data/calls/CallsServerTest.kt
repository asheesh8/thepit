package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.LocalFloor
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Trader
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.delay
import org.junit.Assume
import org.junit.Before

/** Calls over the real live channels, with the database's own rules about who may ring whom. */
class CallsServerTest : LocalFloor() {
    @Before fun onlyWithCalls() = Assume.assumeTrue(System.getenv("CALLS") == "yes")

    private inner class Caller(val trader: Trader, beatMillis: Long) {
        val bell = PretendBell()
        val service = LiveCalls(trader.phone.sync, trader.floor)
        val live =
            LiveLine(checkNotNull(trader.phone.sync.server), scope, beatMillis) {
                trader.phone.sync.ask { _, session -> session.access }
            }
        private val patience = CallPatience(6000, 6000, 3000, 30_000)
        val calls = Calls(service, live, PretendCallTools(scope, bell), scope, patience) { trader.id }

        val isTalking
            get() = calls.call?.stage is Call.Talking

        val lastWords
            get() = (calls.call?.stage as? Call.Ended)?.why

        init {
            calls.listen()
        }
    }

    private suspend fun waitUntil(what: String, isDone: () -> Boolean) {
        repeat(300) {
            if (isDone()) return
            delay(50)
        }
        assertTrue(isDone(), what)
    }

    private suspend fun befriend(a: Trader, b: Trader) {
        a.floor.follow(b.id, true)
        b.floor.follow(a.id, true)
    }

    private suspend fun caller(name: String, beatMillis: Long = 2000) = Caller(trader(name), beatMillis)

    /** The live line needs a moment before it can be rung. */
    private suspend fun settle() = delay(1500)

    @Test
    fun friendsCallEachOther() = test {
        val ann = caller("ann")
        val bo = caller("bo")
        befriend(ann.trader, bo.trader)
        val chat = ann.trader.floor.chatWith(bo.trader.id)
        settle()
        for ((one, two) in listOf(ann to bo, bo to ann)) {
            one.calls.start(checkNotNull(one.service.findRoom(chat)))
            waitUntil("It never rang") { two.calls.call?.stage == Call.Incoming }
            assertEquals(one.trader.id.lowercase(), two.calls.call?.room?.other?.id)
            two.calls.answer()
            waitUntil("They never talked") { one.isTalking && two.isTalking }
            one.calls.hangUp()
            waitUntil("Nobody noticed") { two.lastWords.orEmpty().endsWith("hung up.") }
            two.calls.dismiss()
            // Closer together than this, two invitations are the same call.
            delay(5000)
        }
        val said = ann.trader.floor.messages(chat).map { CallWords.shorten(it.body) }
        assertEquals("started a call", said.last())
    }

    @Test
    fun strangersCanNotRingOrListen() = test {
        val ann = caller("ann")
        val bo = caller("bo")
        // The server takes its time to say no, and answers nothing else meanwhile.
        val eve = caller("eve", beatMillis = 20_000)
        befriend(ann.trader, bo.trader)
        val chat = ann.trader.floor.chatWith(bo.trader.id)
        settle()
        assertNull(eve.service.findRoom(chat))
        assertEquals(false, eve.service.doWeFollowEachOther(bo.trader.id))
        val who = FloorChat.Who(bo.trader.id, "bo")
        try {
            eve.service.ring(bo.trader.id, CallRoom(chat, "bo", people = listOf(who)))
        } catch (_: Server.Failure) {
            // Whether it says no or says nothing, what counts is that nothing rings.
        }
        delay(1000)
        assertEquals(emptyList(), bo.bell.shown)
        val ear = eve.live.join("call:${chat.lowercase()}")
        waitUntil("Nobody turned them away") { ear.isRefused }
    }

    @Test
    fun aGroupTalksWithoutWhoIsBlocked() = test {
        val (ann, bo, cy) = listOf("ann", "bo", "cy").map { caller(it) }
        for (friend in listOf(bo, cy)) befriend(ann.trader, friend.trader)
        val friends = listOf(bo.trader.id, cy.trader.id)
        val chat = ann.trader.floor.group("Night desk", friends)
        bo.trader.floor.block(cy.trader.id, true)
        for (caller in listOf(ann, bo, cy)) {
            val room = checkNotNull(caller.service.findRoom(chat))
            assertEquals("Night desk", room.name)
            caller.calls.start(room)
        }
        waitUntil("Not everyone talks") { ann.isTalking && bo.isTalking && cy.isTalking }
        waitUntil("Somebody is missing") { ann.calls.people.size == 3 }
        val expected = setOf(ann.trader.id, bo.trader.id).mapTo(mutableSetOf()) { it.lowercase() }
        assertEquals(expected, bo.calls.people)
    }

    @Test
    fun aGroupKeepsNotesTogether() = test {
        val ann = caller("ann")
        val bo = caller("bo")
        val eve = caller("eve")
        befriend(ann.trader, bo.trader)
        val chat = ann.trader.floor.group("Night desk", listOf(bo.trader.id))
        assertNull(ann.service.saveSharedNotes("Asia low", "", chat))
        // The other one had them open since before.
        assertEquals("Asia low", bo.service.saveSharedNotes("London high", "", chat))
        assertNull(bo.service.saveSharedNotes("Asia low, London high", "Asia low", chat))
        assertEquals("Asia low, London high", ann.service.loadSharedNotes(chat))
        assertFailsWith<Server.Failure> { eve.service.loadSharedNotes(chat) }
    }
}

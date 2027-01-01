package com.asheesh8.tradejournal.rules

import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assume
import java.net.URI
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.util.UUID
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The Floor against a real database: who can see, say and do what. The same checks the iPhone app has. */
class FloorTest : LocalServer() {
    /** A trader with a phone, signed in, with a name of their own. */
    private inner class Trader(val person: Person) {
        val id = person.id
        val phone = Phone()
        val floor = LiveFloor(phone.sync)
        suspend fun log(result: Int, tag: Tag? = null, note: String = ""): Trade {
            val trade = Trade(result = result, side = Side.short, market = "MNQ", inPlan = tag == null, tag = tag, note = note)
            phone.ledger.add(trade, null); phone.settle()
            return trade
        }
        suspend fun sees(id: String) = floor.feed().any { it.id.equals(id, true) }
    }
    private suspend fun trader(name: String) = Trader(person("${name}_${UUID.randomUUID().toString().take(6)}")).also { it.phone.signIn(it.person) }

    /** These rules aren't in the schema.sql on main yet. */
    private fun newer() = Assume.assumeTrue(System.getenv("NEWER") == "yes")

    private suspend fun friends(a: Trader, b: Trader) { a.floor.follow(b.id, true); b.floor.follow(a.id, true) }
    private suspend fun says(status: Int, work: suspend () -> Unit) { assertEquals(status, assertFailsWith<Server.Failure.Broken> { work() }.status) }
    private suspend fun refused(work: suspend () -> Unit) { assertFailsWith<Server.Failure.Refused> { work() } }
    private fun List<Phrase>.words() = map { it.text }
    private val Trade.ref get() = FloorItem.Ref(FloorItem.Kind.trade, id)

    @Test fun aTradeIsSharedAndTakenBack() = test {
        val ann = trader("ann"); val bo = trader("bo")
        val trade = ann.log(-150, Tag.chased, "left without me")
        assertFalse(bo.sees(trade.id))
        assertNull(bo.floor.thread(trade.ref))
        assertEquals(false, ann.floor.thread(trade.ref)?.item?.shared)
        bo.floor.share(trade.id, true)
        assertFalse(bo.sees(trade.id), "Only its owner can share a trade")
        ann.floor.share(trade.id, true)
        val item = bo.floor.feed(ann.id).first()
        assertEquals(listOf("I lost", "$150", "short\u00A0MNQ.", "It was", "not in my plan.", "I", "chased it."), item.sentence.words())
        assertTrue(item.body == "left without me" && item.inPlan == false && item.name.startsWith("ann") && item.at == trade.at.truncatedTo(java.time.temporal.ChronoUnit.MILLIS))
        ann.floor.remove(trade.ref)
        assertFalse(bo.sees(trade.id))
        ann.phone.settle()
        assertEquals(listOf(trade.id), ann.phone.trades.map { it.id })
    }

    @Test fun propsRepliesAndCallouts() = test {
        val ann = trader("ann"); val bo = trader("bo")
        val trade = ann.log(-150)
        ann.floor.share(trade.id, true)
        repeat(2) { bo.floor.props(trade.ref, true) }
        bo.floor.callOut(trade.id, Callout.GoodLoss, "")
        ann.floor.reply(trade.ref, "it was there")
        val callout = assertNotNull(ann.floor.thread(trade.ref)?.replies?.first { it.kind == FloorReply.Kind.callout })
        ann.floor.answer(callout.id, "thanks")
        val thread = assertNotNull(bo.floor.thread(trade.ref))
        assertTrue(thread.item.props == 1 && thread.item.mine && thread.item.replies == 2)
        val order = FloorThread.order(thread.replies)
        assertEquals(listOf(FloorReply.Kind.callout, FloorReply.Kind.calloutReply, FloorReply.Kind.comment), order.map { it.kind })
        assertEquals(listOf("I call this", "a good loss."), order[0].sentence.words())
        ann.floor.remove(callout)
        assertEquals(3, bo.floor.thread(trade.ref)?.replies?.size, "Nobody takes back what someone else said")
        bo.floor.remove(callout)
        bo.floor.props(trade.ref, false)
        val after = assertNotNull(bo.floor.thread(trade.ref))
        assertTrue(after.item.props == 0 && !after.item.mine && after.replies.map { it.kind } == listOf(FloorReply.Kind.comment))
    }

    @Test fun postsAndTheFeed() = test {
        val ann = trader("ann"); val bo = trader("bo")
        for (n in 1..5) ann.floor.post("No trade is a trade, $n")
        val all = bo.floor.feed(ann.id)
        assertEquals((5 downTo 1).map { "No trade is a trade, $it" }, all.map { it.body })
        assertEquals(2, bo.floor.feed(ann.id, before = all[2].at).size)
        assertTrue(bo.floor.feed(following = true).isEmpty())
        bo.floor.follow(ann.id, true)
        assertEquals(5, bo.floor.feed(following = true).size)
        bo.floor.reply(all[0].ref, "true")
        bo.floor.props(all[0].ref, true)
        val thread = assertNotNull(ann.floor.thread(all[0].ref))
        assertTrue(thread.item.props == 1 && thread.replies.map { it.body } == listOf("true"))
        bo.floor.remove(all[1].ref)
        ann.floor.remove(all[0].ref)
        assertEquals(all.drop(1).map { it.id }, bo.floor.feed(ann.id).map { it.id })
    }

    @Test fun aTraderAndTheirPlan() = test {
        val ann = trader("ann"); val bo = trader("bo")
        for (tag in listOf(null, null, Tag.bored)) ann.floor.share(ann.log(-10, tag).id, true)
        ann.log(-999, Tag.chased)
        val me = ann.floor.me().copy(bio = "NY open only", markets = listOf("futures"))
        ann.floor.save(me)
        says(409) { bo.floor.save(bo.floor.me().copy(name = me.name)) }
        repeat(2) { bo.floor.follow(ann.id, true) }
        val seen = assertNotNull(bo.floor.person(ann.id))
        assertEquals(FloorPerson(ann.id, me.name, "NY open only", null, listOf("futures"), following = true, followers = 1, planned = 2, judged = 3), seen)
        assertEquals(listOf(1, 0), listOf(bo.floor.following(), ann.floor.following()))
        assertFalse(seen.canWrite)
        assertEquals(listOf(ann.id), bo.floor.people(me.name.drop(4).uppercase()).map { it.id })
        assertTrue(bo.floor.people(relation = Relation.mutual).isEmpty())
        ann.floor.follow(bo.id, true)
        assertEquals(listOf(ann.id), bo.floor.people(relation = Relation.mutual).map { it.id })
        assertEquals(0, ann.floor.me().signed)
        for (version in 1..2) ann.floor.sign(version)
        assertEquals(2, ann.floor.me().signed)
    }

    @Test fun chats() = test {
        val ann = trader("ann"); val bo = trader("bo"); val cy = trader("cy")
        refused { ann.floor.chatWith(bo.id) }
        friends(ann, bo)
        val chat = ann.floor.chatWith(bo.id)
        assertEquals(chat, bo.floor.chatWith(ann.id))
        val first = ann.floor.send("  watching Asia high?  ", chat)
        assertEquals("watching Asia high?", first.body)
        bo.floor.send("yes", chat)
        assertEquals(listOf("watching Asia high?", "yes"), ann.floor.messages(chat).map { it.body })
        assertEquals(first.id, ann.floor.messages(chat, first.at).first().id)
        val list = bo.floor.chats()
        assertTrue(list.single().name == ann.floor.me().name && list[0].last?.body == "yes")
        assertTrue(cy.floor.chats().isEmpty() && cy.floor.messages(chat).isEmpty())
        refused { cy.floor.send("hello", chat) }

        refused { ann.floor.group("NY open", listOf(bo.id, cy.id)) }
        friends(ann, cy)
        val group = ann.floor.group("NY open", listOf(bo.id, cy.id))
        cy.floor.send("flat till 9:45", group)
        val seen = bo.floor.chats().first()
        assertTrue(seen.id == group && seen.group && seen.name == "NY open" && seen.people.map { it.id }.toSet() == setOf(ann.id, cy.id) && seen.last?.body == "flat till 9:45")
    }

    @Test fun aBlockHidesBothFromEachOther() = test {
        val ann = trader("ann"); val bo = trader("bo"); val cy = trader("cy")
        friends(ann, bo); friends(ann, cy); friends(bo, cy)
        val chat = ann.floor.chatWith(bo.id); val group = cy.floor.group("All", listOf(ann.id, bo.id))
        bo.floor.send("in the group", group)
        ann.floor.post("from ann"); bo.floor.post("from bo"); cy.floor.post("from cy")
        val byAnn = bo.floor.feed(ann.id).first(); val byCy = bo.floor.feed(cy.id).first()
        bo.floor.reply(byCy.ref, "bo was here")

        ann.floor.block(bo.id, true)
        for ((a, b) in listOf(ann to bo, bo to ann)) {
            assertTrue(a.floor.feed(b.id).isEmpty())
            assertFalse(a.floor.people().any { it.id == b.id })
            assertFalse(a.floor.chats().any { it.id == chat })
            refused { a.floor.follow(b.id, true) }
            refused { a.floor.send("hello?", chat) }
        }
        refused { bo.floor.reply(byAnn.ref, "still here") }
        refused { bo.floor.props(byAnn.ref, true) }
        assertTrue(ann.floor.messages(group).isEmpty())
        assertEquals(1, cy.floor.messages(group).size)
        assertEquals(true, ann.floor.thread(byCy.ref)?.replies?.isEmpty())
        assertNull(bo.floor.person(ann.id))
        assertEquals(true, ann.floor.person(bo.id)?.blocked)
        assertEquals(listOf(bo.id), ann.floor.people(relation = Relation.blocked).map { it.id })
        bo.floor.block(ann.id, false)
        assertNull(bo.floor.person(ann.id), "Only the one who blocked can undo it")
        ann.floor.block(bo.id, false)
        assertEquals(false, bo.floor.person(ann.id)?.following)
        assertTrue(bo.sees(byAnn.id))
    }

    @Test fun leavingAGroup() = test {
        newer()
        val ann = trader("ann"); val bo = trader("bo"); val cy = trader("cy")
        friends(ann, bo); friends(ann, cy); friends(bo, cy)
        val group = ann.floor.group("All", listOf(bo.id, cy.id))
        assertEquals(true, ann.floor.chats().first().mine)
        assertEquals(false, bo.floor.chats().first().mine)
        cy.floor.take(bo.id, group)
        assertEquals(1, bo.floor.chats().size, "Only whoever made the group can take someone out")
        bo.floor.take(bo.id, group)
        assertTrue(bo.floor.chats().isEmpty())
        ann.floor.take(cy.id, group)
        assertTrue(cy.floor.chats().isEmpty())
        refused { cy.floor.send("hello?", group) }
    }

    @Test fun unfollowingEndsWriting() = test {
        newer()
        val ann = trader("ann"); val bo = trader("bo")
        friends(ann, bo)
        val chat = ann.floor.chatWith(bo.id)
        ann.floor.send("Morning", chat)
        bo.floor.follow(ann.id, false)
        refused { ann.floor.send("Still there?", chat) }
        assertEquals(listOf("Morning"), ann.floor.messages(chat).map { it.body })
        assertEquals(false, ann.floor.person(bo.id)?.canWrite)
    }

    @Test fun theFilter() = test {
        val ann = trader("ann"); val bo = trader("bo")
        friends(ann, bo)
        val chat = ann.floor.chatWith(bo.id)
        for (words in listOf("go kill yourself", "k.y.s? no: KYS")) {
            says(422) { ann.floor.post(words) }
            says(422) { ann.floor.send(words, chat) }
            says(422) { ann.floor.save(ann.floor.me().copy(bio = words)) }
        }
        says(422) { ann.floor.group("kys", listOf(bo.id)) }
        for (words in listOf("I killed it on \$NQ today", "Be kind to yourself", "4 of 5 days, \$1,500")) ann.floor.post(words)
        // A private note is the trader's own business. Sharing it isn't.
        val trade = ann.log(-50, note = "kys")
        assertEquals(1, ann.person.rows("entries?id=eq.${trade.id.lowercase()}").size)
        says(422) { ann.floor.share(trade.id, true) }
    }

    @Test fun reporting() = test {
        val ann = trader("ann"); val bo = trader("bo"); val cy = trader("cy")
        bo.floor.post("buy my signals")
        val post = ann.floor.feed(bo.id).first()
        repeat(2) { ann.floor.report(Reported(post), ReportReason.selling) }
        assertFalse(ann.sees(post.id)); assertTrue(cy.sees(post.id))
        assertEquals(1, ann.person.rows("reports?select=kind,target_id").size)
        val hidden = cy.log(-5, note = "private")
        says(404) { ann.floor.report(Reported("trade", hidden.id, cy.id, ""), ReportReason.other) }
        // The names of everything that can be reported are the database's own.
        friends(ann, bo)
        val message = bo.floor.send("hi", bo.floor.chatWith(ann.id))
        ann.floor.report(Reported(message), ReportReason.other)
        ann.floor.report(Reported(assertNotNull(ann.floor.person(bo.id))), ReportReason.other)
        val mine = ann.log(-10); ann.floor.share(mine.id, true)
        bo.floor.reply(mine.ref, "one"); bo.floor.callOut(mine.id, Callout.Late, "two"); bo.floor.answer(ann.floor.thread(mine.ref)!!.replies.first { it.reason != null }.id, "three")
        ann.floor.post("four"); val said = ann.floor.feed(ann.id).first { it.kind == FloorItem.Kind.post }; bo.floor.reply(said.ref, "five")
        for (reply in ann.floor.thread(mine.ref)!!.replies + ann.floor.thread(said.ref)!!.replies) ann.floor.report(Reported(reply), ReportReason.harassing)
        assertEquals(setOf("post", "message", "person", "comment", "callout", "callout_reply", "post_comment"), ann.person.rows("reports?select=kind").map { it["kind"]!!.jsonPrimitive.contentOrNull }.toSet())
    }

    @Test fun pictures() = test {
        newer()
        val ann = trader("ann"); val bo = trader("bo")
        val jpeg = byteArrayOf(-1, -40, -1, -32) + "not much of a picture".toByteArray()
        fun seen(address: String?) = web.send(HttpRequest.newBuilder(URI(assertNotNull(address))).build(), HttpResponse.BodyHandlers.ofByteArray()).body()
        ann.floor.save(jpeg)
        assertContentEquals(jpeg, seen(bo.floor.person(ann.id)?.photo))
        ann.floor.post("", jpeg)
        val post = bo.floor.feed(ann.id).first()
        assertContentEquals(jpeg, seen(post.picture)); assertContentEquals(jpeg, seen(post.photo))
    }

    @Test fun postingTooFast() = test {
        newer()
        val ann = trader("ann")
        for (i in 1..10) ann.floor.post("Post $i")
        says(429) { ann.floor.post("One more") }
    }

    @Test fun signedOut() = test {
        val ann = trader("ann")
        assertTrue(ann.floor.isOpen)
        ann.phone.down = true
        assertFailsWith<Server.Failure.Unreachable> { ann.floor.feed() }
        ann.phone.down = false
        ann.phone.sync.signOut()
        assertFalse(ann.floor.isOpen)
        refused { ann.floor.feed() }; refused { ann.floor.post("hello") }
    }
}

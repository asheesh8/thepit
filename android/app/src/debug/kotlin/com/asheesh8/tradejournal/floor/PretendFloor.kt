package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.key
import com.asheesh8.tradejournal.communityneeds.PretendCommunityNeeds
import com.asheesh8.tradejournal.data.floor.Callout
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.FloorReply
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.floor.FloorThread
import com.asheesh8.tradejournal.data.floor.Relation
import com.asheesh8.tradejournal.data.floor.ReportReason
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.notices.PretendNotices
import com.asheesh8.tradejournal.profile.PretendProfileDetails
import com.asheesh8.tradejournal.profile.refuseRudeWords
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.said
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The Floor with made-up people, for trying the app out and for tests. Nothing leaves the phone. */
class PretendFloor(
    private val ledger: Ledger,
    private val kept: File,
    signed: Boolean = false,
    alone: Boolean = false,
    isOwner: Boolean = false,
    noticesFail: Boolean = false,
) : FloorService {
    private val scope = MainScope()
    private var mine =
        FloorMe(
            new(),
            "me_trading",
            markets = listOf("futures"),
            signed = if (signed || kept.exists()) Floor.RULES else 0,
        )
    private val madeUp = PretendPeople(mine, alone)
    private val items = madeUp.items
    private val said = madeUp.said
    private val who = madeUp.who
    private val rooms = madeUp.rooms
    private val lines = madeUp.lines
    private val pictures = mutableMapOf<String, ByteArray>()

    override val communityNeeds = PretendCommunityNeeds(mine.id, isOwner)
    override val profileDetails = PretendProfileDetails(mine.id)
    override val notices =
        PretendNotices(
            isEmpty = alone,
            failsOnce = noticesFail,
            findMine = { items.filter { it.by == mine.id }.sortedByDescending { it.at } },
            findPhoto = { name -> who.firstOrNull { it.name == name }?.photo },
        )
    override val isOpen
        get() = true

    override val isPretend
        get() = true

    val myId
        get() = mine.id

    val myName
        get() = mine.name

    private fun new() = UUID.randomUUID().toString()

    private fun hidden(id: String) = who.any { it.id == id && it.blocked }

    private fun check(words: String) = refuseRudeWords(words)

    private fun keep(picture: ByteArray) = "kept/${new()}".also { pictures[it] = picture }

    override suspend fun me() = mine

    override suspend fun sign(version: Int) {
        mine = mine.copy(signed = version)
        kept.parentFile?.mkdirs()
        kept.writeText("$version")
    }

    override suspend fun save(me: FloorMe) {
        check(me.bio)
        if (who.any { it.name == me.name }) throw Server.Failure.TurnedDown(409)
        mine = me
    }

    override suspend fun save(photo: ByteArray) {
        mine = mine.copy(photo = keep(photo))
    }

    override suspend fun picture(address: String) =
        pictures[address] ?: javaClass.getResourceAsStream("/pretend/$address")?.use { it.readBytes() }

    override suspend fun feed(of: String?, following: Boolean, before: Instant?) =
        items
            .filter { item ->
                item.shared &&
                    !hidden(item.by) &&
                    (of == null || item.by == of) &&
                    (before == null || item.at < before) &&
                    (!following || who.any { it.id == item.by && it.following })
            }
            .sortedByDescending { it.at }

    override suspend fun thread(ref: FloorItem.Ref): FloorThread? {
        val trade =
            if (ref.kind == FloorItem.Kind.Trade && items.none { it.ref == ref })
                ledger.book.trades.firstOrNull { it.id == ref.id }
            else null
        if (trade != null) {
            val why =
                when (trade.tag) {
                    null -> null
                    Tag.Chased -> "chased"
                    Tag.GettingBack -> "revenge"
                    Tag.TooBig -> "oversized"
                    Tag.MovedStop -> "moved_stop"
                    Tag.Bored -> "boredom"
                    Tag.MissingIt -> "fomo"
                }
            items +=
                FloorItem(
                    FloorItem.Kind.Trade,
                    trade.id,
                    trade.at,
                    mine.id,
                    mine.name,
                    mine.photo,
                    trade.market,
                    trade.side.label,
                    trade.result.toLong(),
                    listOfNotNull(if (trade.inPlan) "planned" else "unplanned", why),
                    trade.note,
                    shared = false,
                )
        }
        return items
            .firstOrNull { it.ref == ref }
            ?.let { FloorThread(it, said[ref.id].orEmpty().filter { reply -> !hidden(reply.by) }) }
    }

    private fun change(id: String, change: (FloorItem) -> FloorItem) {
        val i = items.indexOfFirst { it.id == id }
        if (i >= 0) items[i] = change(items[i])
    }

    private fun count(id: String) =
        change(id) { item -> item.copy(replies = said[id].orEmpty().count { it.under == null }) }

    override suspend fun props(ref: FloorItem.Ref, on: Boolean) =
        change(ref.id) { if (it.mine == on) it else it.copy(mine = on, props = it.props + if (on) 1 else -1) }

    override suspend fun post(body: String, picture: ByteArray?) {
        check(body)
        items +=
            FloorItem(
                FloorItem.Kind.Post,
                new(),
                Clock.now,
                mine.id,
                mine.name,
                mine.photo,
                body = body,
                picture = picture?.let(::keep),
            )
    }

    override suspend fun remove(ref: FloorItem.Ref) {
        if (ref.kind == FloorItem.Kind.Trade) share(ref.id, false) else items.removeAll { it.ref == ref }
    }

    override suspend fun share(trade: String, on: Boolean) = change(trade) { it.copy(shared = on) }

    private fun say(on: String, kind: FloorReply.Kind, body: String, reason: Callout? = null, under: String? = null) {
        check(body)
        said[on] =
            said[on].orEmpty() +
                FloorReply(kind, new(), mine.id, mine.name, mine.photo, body, reason?.key, under, Clock.now)
        count(on)
    }

    override suspend fun reply(to: FloorItem.Ref, body: String) =
        say(to.id, if (to.kind == FloorItem.Kind.Trade) FloorReply.Kind.Comment else FloorReply.Kind.PostComment, body)

    override suspend fun callOut(trade: String, what: Callout, body: String) =
        say(trade, FloorReply.Kind.Callout, body, what)

    override suspend fun answer(callout: String, body: String) {
        said.entries
            .firstOrNull { (_, all) -> all.any { it.id == callout } }
            ?.let { say(it.key, FloorReply.Kind.CalloutReply, body, under = callout) }
    }

    override suspend fun remove(reply: FloorReply) {
        for (id in said.keys.toList()) {
            said[id] = said[id].orEmpty().filter { it.id != reply.id && it.under != reply.id }
            count(id)
        }
    }

    override suspend fun person(id: String): FloorPerson? {
        if (id != mine.id) return who.firstOrNull { it.id == id }
        val shared = items.filter { it.by == id && it.shared && it.inPlan != null }
        return FloorPerson(
            id,
            mine.name,
            mine.bio,
            mine.photo,
            mine.markets,
            followers = 3,
            planned = shared.count { it.inPlan == true },
            judged = shared.size,
        )
    }

    override suspend fun following() = who.count { it.following }

    override suspend fun people(search: String, relation: Relation) = who.filter {
        (search.isEmpty() || search.lowercase() in it.name) &&
            it.blocked == (relation == Relation.Blocked) &&
            (relation != Relation.Mutual || it.canWrite)
    }

    private fun person(id: String, change: (FloorPerson) -> FloorPerson) {
        val i = who.indexOfFirst { it.id == id }
        if (i >= 0) who[i] = change(who[i])
    }

    override suspend fun follow(id: String, on: Boolean) =
        person(id) {
            if (it.following == on) it else it.copy(following = on, followers = (it.followers ?: 0) + if (on) 1 else -1)
        }

    override suspend fun block(id: String, on: Boolean) =
        person(id) {
            if (on) it.copy(blocked = true, following = false, followsMe = false) else it.copy(blocked = false)
        }

    override suspend fun report(what: Reported, reason: ReportReason) {
        items.removeAll { it.id == what.id }
        communityNeeds.hide(what.id)
        profileDetails.hide(what.id)
        for (id in said.keys.toList()) {
            said[id] = said[id].orEmpty().filter { it.id != what.id }
            count(id)
        }
        for (id in lines.keys.toList()) lines[id] = lines[id].orEmpty().filter { it.id != what.id }
    }

    override suspend fun chats() = rooms.filter { it.group || !hidden(it.people[0].id) }.sortedByDescending { it.at }

    override suspend fun messages(chat: String, since: Instant?) =
        lines[chat].orEmpty().filter { !hidden(it.by) && (since == null || it.at >= since) }

    override suspend fun send(body: String, chat: String): FloorMessage {
        check(body)
        val message = FloorMessage(new(), mine.id, mine.name, body, Clock.now)
        put(message, chat)
        // Somebody writes back, so there is something to see.
        rooms
            .firstOrNull { it.id == chat }
            ?.people
            ?.firstOrNull()
            ?.let { other ->
                val answer =
                    listOf("Good. Hold to it.", "What did you say this morning?", "Same here.")[
                        lines[chat].orEmpty().size % 3]
                scope.launch {
                    delay(2000)
                    put(FloorMessage(new(), other.id, other.name, answer, Clock.now), chat)
                }
            }
        return message
    }

    /** A call writes in its chat too, and nobody writes back to that. */
    fun writeFromCall(words: String, chat: String) =
        put(FloorMessage(new(), mine.id, mine.name, words, Clock.now), chat)

    private fun put(message: FloorMessage, chat: String) {
        lines[chat] = lines[chat].orEmpty() + message
        val i = rooms.indexOfFirst { it.id == chat }
        if (i >= 0) rooms[i] = rooms[i].copy(last = message, at = message.at)
    }

    override suspend fun chatWith(person: String) =
        rooms.firstOrNull { !it.group && it.people.firstOrNull()?.id == person }?.id
            ?: madeUp.room(who.filter { it.id == person }, null, emptyList())

    override suspend fun take(person: String, outOf: String) {
        if (person == mine.id) rooms.removeAll { it.id == outOf }
        else {
            val i = rooms.indexOfFirst { it.id == outOf }
            if (i >= 0) rooms[i] = rooms[i].copy(people = rooms[i].people.filter { it.id != person })
        }
    }

    override suspend fun group(title: String, people: List<String>) =
        madeUp.room(who.filter { it.id in people }, title, emptyList())

    companion object {
        /** The chat that the sample message came from. */
        const val MESSAGE_ROOM = "00000000-0000-0000-0000-0000000000aa"
    }
}

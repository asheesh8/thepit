package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.key
import com.asheesh8.tradejournal.data.floor.Callout
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.FloorReply
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.said
import java.time.Instant
import java.util.UUID

/** The made-up people of [PretendFloor], and what they wrote. Without them, [alone], nobody is followed. */
class PretendPeople(private val mine: FloorMe, alone: Boolean) {
    val items = mutableListOf<FloorItem>()
    val said = mutableMapOf<String, List<FloorReply>>()
    val who = mutableListOf<FloorPerson>()
    val rooms = mutableListOf<FloorChat>()
    val lines = mutableMapOf<String, List<FloorMessage>>()

    private val marcus =
        add("marcus", "Funded. NY open only. Working on not chasing.", "marcus.jpg", !alone, true, 18, 24)
    private val dee =
        add("dee_trades", "Sweeps and fair value gaps. Three trades a day, max.", "dee.jpg", !alone, true, 31, 33)
    private val kofi = add("kofi", "Combine number four.", "kofi.jpg", !alone, true, 9, 16)
    private val lena = add("lena_es", "ES only.", "lena.jpg", false, true, 12, 13)

    init {
        add("tobias", "", null, false, false, 0, 0)
        fillFeed()
        addOlderTrades()
        if (!alone) addMyOwn()
        addReplies()
        addChats()
    }

    private fun fillFeed() {
        items +=
            listOf(
                trade(
                    marcus,
                    25,
                    -150,
                    "short",
                    "MNQ",
                    listOf("unplanned", "chased"),
                    "Saw it leave without me and hit market. Asia high wasn’t even swept yet.",
                    4,
                ),
                post(dee, 37, "No trade is a trade.", 11, on = true),
                trade(
                    kofi,
                    72,
                    220,
                    "long",
                    "MES",
                    listOf("planned"),
                    "Waited for the sweep of Asia low. Out at London high.",
                    6,
                    "chart.png",
                ),
                trade(
                    lena,
                    95,
                    -80,
                    "long",
                    "ES",
                    listOf("planned"),
                    "Stopped out, then it ran. Same stop tomorrow.",
                    9,
                ),
                post(
                    kofi,
                    1_300,
                    "Passed the combine on the fourth try. What changed: I stopped trading after two losses, every single day, even the days I was sure.",
                    23,
                ),
                trade(dee, 1_420, 340, "short", "MNQ", listOf("planned", "cut_early"), props = 7),
                trade(marcus, 1_500, -210, "long", "NQ", listOf("revenge", "oversized"), props = 2),
                post(
                    lena,
                    1_600,
                    "Long one, because I kept asking myself what changed this month. I stopped looking at the number. I write the stop down before the open, I say it out loud, and when it’s gone I close the laptop and go outside. The first week I hated it. The second week I missed two good moves and lived. By the third I noticed I was sleeping. I’m not better at reading ES than I was in November. I’m just not there any more for the trades that used to cost me the whole week. That’s it. That’s the edge, for now.",
                    31,
                ),
                post(lena, 2_900, "Flat and fine.", 5),
            )
    }

    /** So that how they stuck to the plan can be seen beside their names. */
    private fun addOlderTrades() {
        for ((by, kept) in listOf(marcus to "10110111", dee to "111110111")) kept.forEachIndexed { i, one ->
            items +=
                trade(
                    by,
                    11_000L + i * 1_440,
                    if (i % 3 == 0) -90 else 130,
                    if (i % 2 == 0) "long" else "short",
                    "MNQ",
                    if (one == '1') listOf("planned") else listOf("unplanned", "fomo"),
                    props = i % 4,
                )
        }
    }

    /** What this trader shared before. */
    private fun addMyOwn() {
        val me = FloorPerson(mine.id, mine.name)
        items +=
            listOf(
                trade(
                    me,
                    4_400,
                    180,
                    "long",
                    "MES",
                    listOf("planned"),
                    "Waited for the London high to go first.",
                    3,
                ),
                trade(me, 5_900, -120, "short", "MNQ", listOf("unplanned", "boredom")),
                trade(me, 7_300, 260, "long", "MNQ", listOf("planned"), props = 5),
            )
    }

    private fun addReplies() {
        val callout =
            reply(dee, 23, "The level was right there. Wait for it.", FloorReply.Kind.Callout, Callout.Emotional)
        said[items[0].id] =
            listOf(
                callout,
                reply(marcus, 21, "Yeah. I know.", FloorReply.Kind.CalloutReply, under = callout.id),
                reply(kofi, 16, "Did the same thing Tuesday. Walk away for a bit."),
            )
        said[items[1].id] = listOf(reply(marcus, 30, "Needed this one today.", FloorReply.Kind.PostComment))
        said[items[3].id] = listOf(reply(dee, 90, "", FloorReply.Kind.Callout, Callout.GoodLoss))
        for (i in items.indices) items[i] =
            items[i].copy(replies = said[items[i].id].orEmpty().count { it.under == null })
    }

    private fun addChats() {
        room(
            listOf(marcus),
            null,
            listOf(
                line(marcus.id, marcus.name, 31, "you still watching Asia high?"),
                line(mine.id, mine.name, 29, "Yes. Not touching it till it sweeps."),
                line(marcus.id, marcus.name, 28, "ok I’m holding you to that"),
            ),
            PretendFloor.MESSAGE_ROOM,
        )
        room(
            listOf(marcus, dee, kofi),
            "NY open crew",
            listOf(line(dee.id, dee.name, 48, "morning"), line(kofi.id, kofi.name, 41, "flat till 9:45 for me")),
        )
        room(
            listOf(dee),
            null,
            listOf(
                line(dee.id, dee.name, 2_900, "you said two trades"),
                line(mine.id, mine.name, 2_890, "that one’s on me"),
            ),
        )
    }

    private fun trade(
        by: FloorPerson,
        minutes: Long,
        result: Long,
        side: String,
        market: String,
        tags: List<String>,
        note: String = "",
        props: Int = 0,
        picture: String? = null,
    ) =
        FloorItem(
            FloorItem.Kind.Trade,
            new(),
            ago(minutes),
            by.id,
            by.name,
            by.photo,
            market,
            side,
            result,
            tags,
            note,
            picture = picture,
            props = props,
        )

    private fun post(by: FloorPerson, minutes: Long, words: String, props: Int = 0, on: Boolean = false) =
        FloorItem(
            FloorItem.Kind.Post,
            new(),
            ago(minutes),
            by.id,
            by.name,
            by.photo,
            body = words,
            props = props,
            mine = on,
        )

    private fun reply(
        by: FloorPerson,
        minutes: Long,
        words: String,
        kind: FloorReply.Kind = FloorReply.Kind.Comment,
        reason: Callout? = null,
        under: String? = null,
    ) = FloorReply(kind, new(), by.id, by.name, by.photo, words, reason?.key, under, ago(minutes))

    private fun line(by: String, name: String, minutes: Long, words: String) =
        FloorMessage(new(), by, name, words, ago(minutes))

    private fun add(
        name: String,
        bio: String,
        photo: String?,
        following: Boolean,
        followsMe: Boolean,
        planned: Int,
        judged: Int,
    ) =
        FloorPerson(
                new(),
                name,
                bio,
                photo,
                if (judged > 0) listOf("futures") else emptyList(),
                following,
                followsMe,
                followers = judged / 2,
                planned = planned,
                judged = judged,
            )
            .also { who += it }

    fun room(
        people: List<FloorPerson>,
        title: String?,
        messages: List<FloorMessage>,
        id: String = new(),
    ): String {
        rooms +=
            FloorChat(
                id,
                title != null,
                title != null && messages.isEmpty(),
                title.orEmpty(),
                people.map { FloorChat.Who(it.id, it.name, it.photo) },
                messages.lastOrNull()?.at ?: Clock.now,
                messages.lastOrNull(),
            )
        lines[id] = messages
        return id
    }
}

private fun new() = UUID.randomUUID().toString()

private fun ago(minutes: Long): Instant = Clock.now.minusSeconds(minutes * 60)

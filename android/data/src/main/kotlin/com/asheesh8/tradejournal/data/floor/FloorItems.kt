package com.asheesh8.tradejournal.data.floor

import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.plan
import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/** The database gives every time on the Floor in milliseconds. */
internal object Millis : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("Millis", PrimitiveKind.LONG)

    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeLong(value.toEpochMilli())

    override fun deserialize(decoder: Decoder): Instant = Instant.ofEpochMilli(decoder.decodeLong())
}

/** What traders put on the Floor: a shared trade, or something they said. */
@Serializable
data class FloorItem(
    val kind: Kind,
    val id: String,
    @Serializable(Millis::class) val at: Instant,
    val by: String,
    val name: String,
    val photo: String? = null,
    val symbol: String? = null,
    val side: String? = null,
    /** Whole dollars. Null when the trader didn't say. Long, so one silly number can't break the feed for everyone. */
    val result: Long? = null,
    val tags: List<String>? = null,
    val body: String = "",
    /** What they'd do differently, from the website's form. */
    val next: String? = null,
    /** A backtest, not real money. */
    val practice: Boolean? = null,
    val picture: String? = null,
    val shared: Boolean = true,
    val props: Int = 0,
    /** This trader gave props. */
    val mine: Boolean = false,
    val replies: Int = 0,
) {
    @Serializable
    enum class Kind(val key: String) {
        @SerialName("trade") Trade("trade"),
        @SerialName("post") Post("post"),
    }

    data class Ref(val kind: Kind, val id: String)

    val ref
        get() = Ref(kind, id)

    /** Null when the trader didn't say either way. */
    val inPlan: Boolean?
        get() =
            when {
                kind != Kind.Trade || tags == null -> null
                tags.any { it in off } -> false
                "planned" in tags || "followed_rules" in tags -> true
                else -> null
            }

    /** The trade as its trader would say it, or their own words. */
    val sentence: List<Phrase>
        get() =
            if (kind == Kind.Post) {
                if (body.isEmpty()) emptyList() else listOf(mine(body))
            } else
                buildList {
                    if (practice == true) add(app("In a backtest,"))
                    when {
                        result == null -> add(app("I traded"))
                        result == 0L -> {
                            add(app("I"))
                            add(mine("broke even"))
                        }
                        else -> {
                            add(app(if (result < 0) "I lost" else "I made"))
                            add(mine(abs(result).dollars))
                        }
                    }
                    val what =
                        listOfNotNull(side.takeIf { it != "flat" }, symbol)
                            .filter { it.isNotEmpty() }
                            .joinToString("\u00A0")
                    add(mine("${what.ifEmpty { "a trade" }}."))
                    inPlan?.let {
                        add(app("It was"))
                        add(plan(it))
                    }
                    // Two at most. The rest are on the website.
                    val did =
                        did.filter { tags?.contains(it.first) == true }.take(2).joinToString(" and ") { it.second }
                    if (did.isNotEmpty()) {
                        add(app("I"))
                        add(mine("$did."))
                    }
                }

    /** How a long post begins, for the feed. Null when all of it fits there. */
    val beginning: String?
        get() {
            val lines = body.lines().filter { it.isNotBlank() }
            if (body.length <= 320 && lines.size <= 8) return null
            val start = lines.take(6).joinToString("\n").take(240)
            return start.substringBeforeLast(' ') + "…"
        }

    /** "Short MNQ". */
    val what: String?
        get() =
            listOfNotNull(side.takeIf { it != "flat" }?.replaceFirstChar(Char::uppercase), symbol)
                .filter { it.isNotEmpty() }
                .joinToString(" ")
                .ifEmpty { null }

    private val told
        get() = if (inPlan == false) faults.firstOrNull { tags?.contains(it.first) == true } else null

    /** Why it wasn't in the plan, in a word or two. */
    val fault: String?
        get() = told?.second

    /** What else the trader marked on it: "Went too big and moved my stop." */
    val more: String?
        get() {
            if (kind == Kind.Post) return null
            val words =
                did.filter { tags?.contains(it.first) == true && it.first != told?.first }
                    .take(2)
                    .joinToString(" and ") { it.second }
            return if (words.isEmpty()) null else words.replaceFirstChar(Char::uppercase) + "."
        }

    companion object {
        private val faults =
            listOf("chased" to "chased it", "revenge" to "revenge", "fomo" to "FOMO", "boredom" to "bored")
        private val off = setOf("unplanned", "fomo", "revenge", "chased", "boredom")
        private val did =
            listOf(
                "chased" to "chased it",
                "revenge" to "was getting it back",
                "fomo" to "was scared of missing it",
                "boredom" to "was bored",
                "oversized" to "went too big",
                "moved_stop" to "moved my stop",
                "held_too_long" to "held too long",
                "cut_early" to "took profit early",
                "hesitated" to "hesitated",
                "clean_entry" to "got a clean entry",
                "scaled_well" to "scaled well",
            )
    }
}

@Serializable
data class FloorReply(
    val kind: Kind,
    val id: String,
    val by: String,
    val name: String,
    val photo: String? = null,
    val body: String = "",
    val reason: String? = null,
    /** The callout this answers. */
    val under: String? = null,
    @Serializable(Millis::class) val at: Instant,
) {
    @Serializable
    enum class Kind {
        @SerialName("comment") Comment,
        @SerialName("post_comment") PostComment,
        @SerialName("callout") Callout,
        @SerialName("callout_reply") CalloutReply,
    }

    val sentence: List<Phrase>
        get() =
            if (kind != Kind.Callout) listOf(app(body))
            else
                buildList {
                    add(app("I call this"))
                    add(mine("${Callout.of(reason).label}."))
                    if (body.isNotEmpty()) add(app(body))
                }
}

/** What one trader can call another's trade. The same list the website has. */
enum class Callout(val key: String, val label: String) {
    GoodLoss("good_loss", "a good loss"),
    Clean("clean_execution", "clean"),
    Late("late_entry", "a late entry"),
    Emotional("emotional_trade", "an emotional trade"),
    Big("oversized", "oversized"),
    MovedStop("moved_stop", "a moved stop"),
    NoWayOut("no_invalidation", "a trade with no way to be wrong"),
    WrongSetup("strategy_mismatch", "not your setup"),
    Other("other", "worth a second look");

    companion object {
        fun of(key: String?) = entries.firstOrNull { it.key == key } ?: Other
    }
}

data class FloorThread(val item: FloorItem, val replies: List<FloorReply>) {
    companion object {
        /** Oldest first, with each answer right under the callout it answers. */
        fun order(replies: List<FloorReply>): List<FloorReply> {
            val answers = replies.filter { it.under != null }.groupBy { it.under }
            return replies.filter { it.under == null }.flatMap { listOf(it) + answers[it.id].orEmpty() }
        }
    }
}

@Serializable
data class FloorPerson(
    val id: String,
    val name: String,
    val bio: String = "",
    val photo: String? = null,
    val markets: List<String> = emptyList(),
    val following: Boolean = false,
    val followsMe: Boolean = false,
    val blocked: Boolean = false,
    val followers: Int? = null,
    /** Shared trades that were in the plan, out of those where the trader said. */
    val planned: Int? = null,
    val judged: Int? = null,
) {
    /** Only people who follow each other can write to each other. */
    val canWrite
        get() = following && followsMe && !blocked
}

@Serializable
data class FloorMe(
    val id: String,
    val name: String,
    val bio: String = "",
    val photo: String? = null,
    val markets: List<String> = emptyList(),
    /** Which version of the Floor's rules they signed. Zero for none. */
    val signed: Int = 0,
)

@Serializable
data class FloorMessage(
    val id: String,
    val by: String,
    val name: String,
    val body: String,
    @Serializable(Millis::class) val at: Instant,
)

@Serializable
data class FloorChat(
    val id: String,
    val group: Boolean,
    /** This trader made the group, so they can take people out of it. */
    val mine: Boolean = false,
    val title: String = "",
    val people: List<Who> = emptyList(),
    @Serializable(Millis::class) val at: Instant,
    val last: FloorMessage? = null,
) {
    @Serializable data class Who(val id: String, val name: String, val photo: String? = null)

    val name
        get() = if (group) title else people.firstOrNull()?.name ?: "someone who left"

    val photo
        get() = if (group) null else people.firstOrNull()?.photo
}

/** [key] is the word the database knows. */
enum class ReportReason(val key: String, val label: String) {
    Hateful("hateful", "threatening or hateful"),
    Harassing("harassing", "harassing someone"),
    Sexual("sexual", "sexual"),
    Selling("selling", "selling something"),
    Other("other", "wrong some other way"),
}

/** Something that can be reported. The names are the database's. */
data class Reported(val kind: String, val id: String, val by: String, val name: String) {
    constructor(item: FloorItem) : this(item.kind.key, item.id, item.by, item.name)

    constructor(
        reply: FloorReply
    ) : this(
        when (reply.kind) {
            FloorReply.Kind.Comment -> "comment"
            FloorReply.Kind.PostComment -> "post_comment"
            FloorReply.Kind.Callout -> "callout"
            FloorReply.Kind.CalloutReply -> "callout_reply"
        },
        reply.id,
        reply.by,
        reply.name,
    )

    constructor(message: FloorMessage) : this("message", message.id, message.by, message.name)

    constructor(person: FloorPerson) : this("person", person.id, person.id, person.name)
}

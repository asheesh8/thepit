package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.rules.of
import java.time.DateTimeException
import java.time.Instant
import java.time.OffsetDateTime
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/** Something another trader did that is about me. */
@Serializable
data class Notice(
    val id: String,
    val kind: Kind,
    /** Who did it, without the @. */
    @SerialName("who") val name: String,
    /** Where their photo is. */
    val photo: String? = null,
    /** The market of the trade it's about. Null for a post. */
    @SerialName("symbol") val market: String? = null,
    /** What they wrote, if they wrote something. */
    val words: String? = null,
    @SerialName("entry") val tradeId: String? = null,
    @SerialName("post") val postId: String? = null,
    @Serializable(ServerTime::class) val at: Instant,
) {
    @Serializable
    enum class Kind {
        @SerialName("follow") Follow,
        @SerialName("props") Props,
        @SerialName("callout") Callout,
        @SerialName("comment") Comment,
        @SerialName("review") Review,
    }

    /** The trade or post it's about. Null when someone followed me. */
    val subject: FloorItem.Ref?
        get() =
            when {
                tradeId != null -> FloorItem.Ref(FloorItem.Kind.Trade, tradeId)
                postId != null -> FloorItem.Ref(FloorItem.Kind.Post, postId)
                else -> null
            }

    /** What happened, as words after the name. */
    val deed: String
        get() {
            val what = if (market == null) "my post" else "my $market trade"
            return when (kind) {
                Kind.Follow -> "started following me"
                Kind.Props -> "gave $what props"
                Kind.Callout -> "called out $what"
                Kind.Comment -> "wrote on $what"
                Kind.Review -> "opened a review of $what"
            }
        }
}

/** One line on the Notices page. */
data class NoticeLine(
    /** The newest of them. */
    val notice: Notice,
    /** How many more people did the same. */
    val otherCount: Int = 0,
) {
    /** "kofi and 2 others gave my MES trade props" without the name. */
    val deed: String
        get() = if (otherCount == 0) notice.deed else "and ${otherCount.of("other")} ${notice.deed}"
}

/** Props for the same thing share a line, or one good trade would fill the page. */
fun List<Notice>.groupIntoLines(): List<NoticeLine> {
    val lines = mutableListOf<NoticeLine>()
    val lineOfSubject = mutableMapOf<FloorItem.Ref, Int>()
    for (notice in this) {
        val subject = notice.subject.takeIf { notice.kind == Notice.Kind.Props }
        val line = lineOfSubject[subject]
        if (line != null) {
            lines[line] = lines[line].copy(otherCount = lines[line].otherCount + 1)
            continue
        }
        if (subject != null) lineOfSubject[subject] = lines.size
        lines += NoticeLine(notice)
    }
    return lines
}

/** The way the database writes a time, such as "2027-01-01T15:07:00.25+00:00". */
internal object ServerTime : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("ServerTime", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): Instant =
        try {
            OffsetDateTime.parse(decoder.decodeString()).toInstant()
        } catch (wrong: DateTimeException) {
            throw SerializationException("Not a time", wrong)
        }
}

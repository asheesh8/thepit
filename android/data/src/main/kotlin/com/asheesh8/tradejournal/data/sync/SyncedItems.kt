package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.LedgerBook
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.syncedJson
import java.time.Instant
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive

/**
 * Everything the trader wrote, cut into pieces that can travel one at a time. Each piece is plain text in one fixed
 * form, so two phones holding the same thing hold the same text. The iPhone app reads and writes the same pieces.
 */
class SyncedItems(checkIns: List<CheckIn>?, book: LedgerBook) {
    /** Accounts go first, because the website names a trade after its account. [key] is the word the server knows. */
    enum class Kind(val key: String) {
        Account("account"),
        State("state"),
        Trade("trade"),
        Closing("closing"),
        Money("money"),
        Week("week"),
        CheckIn("checkin");

        companion object {
            fun of(key: String) = requireNotNull(entries.find { it.key == key }) { "No kind called $key" }
        }
    }

    @Serializable(KeyText::class) data class Key(val kind: Kind, val key: String)

    private object KeyText : KSerializer<Key> {
        override val descriptor = PrimitiveSerialDescriptor("Key", PrimitiveKind.STRING)

        override fun serialize(encoder: Encoder, value: Key) = encoder.encodeString("${value.kind.key}/${value.key}")

        override fun deserialize(decoder: Decoder) =
            decoder.decodeString().split("/", limit = 2).let { Key(Kind.of(it[0]), it[1]) }
    }

    /** What only matters today: the walk, a day stopped early, a day opened again. */
    @Serializable
    internal data class Today(
        val hold: Hold? = null,
        val doneDay: TradingDay? = null,
        val doneCount: Int? = null,
        val reopened: Closing? = null,
        val taken: LedgerBook.Taken? = null,
    )

    val items: Map<Key, String> = buildMap {
        fun <T> put(all: List<T>, kind: Kind, serializer: KSerializer<T>, key: (T) -> String) = all.forEach {
            put(Key(kind, key(it)), text(serializer, it))
        }
        put(checkIns.orEmpty(), Kind.CheckIn, CheckIn.serializer()) { it.day.key }
        put(book.accounts, Kind.Account, PropAccount.serializer()) { it.id.lowercase() }
        put(book.trades, Kind.Trade, Trade.serializer()) { it.id.lowercase() }
        put(book.closings, Kind.Closing, Closing.serializer()) { it.day.key }
        put(book.money, Kind.Money, Money.serializer()) { it.id.lowercase() }
        put(book.weeks, Kind.Week, WeekNote.serializer()) { it.week.key }
        val now = Today(book.hold, book.doneDay, book.doneCount, book.reopened, book.taken)
        if (now != Today()) put(today, text(Today.serializer(), now))
    }

    /** One row from the server. */
    class Row(row: JsonObject) {
        val key = Key(Kind.of(row.getValue("kind").jsonPrimitive.content), row.getValue("key").jsonPrimitive.content)
        val rev = row.getValue("rev").jsonPrimitive.int
        private val sent = row["body"]?.takeIf { it != JsonNull }
        /** In this phone's own form. Null when it was deleted, or when this version of the app can't read it. */
        val body = sent?.let { text(key.kind, it) }
        val unreadable = sent != null && body == null
    }

    companion object {
        internal val today = Key(Kind.State, "today")

        private fun sorted(value: JsonElement): JsonElement =
            when (value) {
                is JsonObject -> JsonObject(value.entries.sortedBy { it.key }.associate { it.key to sorted(it.value) })
                is JsonArray -> JsonArray(value.map(::sorted))
                else -> value
            }

        fun <T> text(serializer: KSerializer<T>, value: T): String =
            sorted(syncedJson.encodeToJsonElement(serializer, value)).toString()

        fun <T> read(serializer: KSerializer<T>, text: String): T? =
            try {
                syncedJson.decodeFromString(serializer, text)
            } catch (_: IllegalArgumentException) {
                null
            }

        private fun text(kind: Kind, body: JsonElement): String? {
            fun <T> own(serializer: KSerializer<T>) =
                try {
                    text(serializer, syncedJson.decodeFromJsonElement(serializer, body))
                } catch (_: IllegalArgumentException) {
                    null
                }
            return when (kind) {
                Kind.CheckIn -> own(CheckIn.serializer())
                Kind.Trade -> own(Trade.serializer())
                Kind.Closing -> own(Closing.serializer())
                Kind.Account -> own(PropAccount.serializer())
                Kind.Money -> own(Money.serializer())
                Kind.Week -> own(WeekNote.serializer())
                Kind.State -> own(Today.serializer())
            }
        }

        /** This phone and another one changed the same thing. Never null unless both deleted it. */
        internal fun settle(kind: Kind, here: String?, there: String?, day: TradingDay): String? {
            // Something written beats something deleted.
            if (here == null) return there
            if (there == null) return here
            fun <T> both(serializer: KSerializer<T>, keepHere: (T, T) -> Boolean): String {
                val a = read(serializer, here) ?: return here
                val b = read(serializer, there) ?: return here
                return if (keepHere(a, b)) here else there
            }
            return when (kind) {
                // The morning's promise was made once. Signing again on another phone doesn't loosen it.
                Kind.CheckIn ->
                    both(CheckIn.serializer()) { a, b -> (a.signedAt ?: Instant.MAX) <= (b.signedAt ?: Instant.MAX) }
                Kind.Closing ->
                    both(Closing.serializer()) { a, b -> (a.signedAt ?: Instant.MIN) >= (b.signedAt ?: Instant.MIN) }
                // The smaller room, so the app never shows more dollars left than either phone did.
                Kind.Account ->
                    both(PropAccount.serializer()) { a, b ->
                        val roomA = a.room(day)
                        val roomB = b.room(day)
                        if (roomA == null || roomB == null || roomA == roomB) a.typedAt >= b.typedAt else roomA < roomB
                    }
                else -> here
            }
        }
    }
}

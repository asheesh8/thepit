package com.asheesh8.tradejournal.data.floor

import com.asheesh8.tradejournal.data.notices.LiveNotices
import com.asheesh8.tradejournal.data.notices.NoticesService
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Server.Companion.read
import com.asheesh8.tradejournal.data.sync.Sync
import java.time.Instant
import java.util.Locale
import java.util.UUID
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Where the Floor comes from: ThePit's server, or made-up people for trying the app out. Everything can throw
 * [Server.Failure].
 */
interface FloorService {
    /** Someone is signed in. */
    val isOpen: Boolean
    /** Everyone here is made up. */
    val isPretend: Boolean
    val communityNeeds: CommunityNeedsService
    val profileDetails: ProfileDetailsService
    val notices: NoticesService

    suspend fun me(): FloorMe

    suspend fun sign(version: Int)

    suspend fun feed(of: String? = null, following: Boolean = false, before: Instant? = null): List<FloorItem>

    suspend fun thread(ref: FloorItem.Ref): FloorThread?

    suspend fun props(ref: FloorItem.Ref, on: Boolean)

    /** The picture is a JPEG, already small. */
    suspend fun post(body: String, picture: ByteArray? = null)

    suspend fun remove(ref: FloorItem.Ref)

    suspend fun share(trade: String, on: Boolean)

    suspend fun reply(to: FloorItem.Ref, body: String)

    suspend fun callOut(trade: String, what: Callout, body: String)

    suspend fun answer(callout: String, body: String)

    suspend fun remove(reply: FloorReply)

    suspend fun person(id: String): FloorPerson?

    /** How many people this trader follows. */
    suspend fun following(): Int

    suspend fun people(search: String = "", relation: Relation = Relation.All): List<FloorPerson>

    suspend fun follow(id: String, on: Boolean)

    suspend fun block(id: String, on: Boolean)

    suspend fun report(what: Reported, reason: ReportReason)

    suspend fun save(me: FloorMe)

    suspend fun save(photo: ByteArray)

    suspend fun chats(): List<FloorChat>

    suspend fun messages(chat: String, since: Instant? = null): List<FloorMessage>

    suspend fun send(body: String, chat: String): FloorMessage

    suspend fun chatWith(person: String): String

    suspend fun group(title: String, people: List<String>): String

    /** Takes someone out of a group: the trader themselves, or anyone in a group they made. */
    suspend fun take(person: String, outOf: String)

    /** One of the pictures the Floor named, or null when it isn't there. */
    suspend fun picture(address: String): ByteArray?
}

/** Which people to list. [key] is the word the database knows. */
enum class Relation(val key: String) {
    All("all"),
    Mutual("mutual"),
    Blocked("blocked"),
}

/** The real Floor. Everything goes through the trader's own sign-in, and the database decides what they may see. */
class LiveFloorService(private val sync: Sync) : FloorService {
    override val isOpen
        get() = sync.isOn

    override val isPretend
        get() = false

    override val communityNeeds = LiveCommunityNeeds(this)
    override val profileDetails = LiveProfileDetails(this)
    override val notices = LiveNotices(this)

    override suspend fun me() =
        one("floor_me", FloorMe.serializer())?.let { it.copy(photo = ours(it.photo)) }
            ?: throw Server.Failure.NotThere()

    override suspend fun sign(version: Int) =
        write(
            "floor_rules_signed?on_conflict=user_id",
            row("version" to version),
            prefer = "resolution=merge-duplicates",
        )

    override suspend fun feed(of: String?, following: Boolean, before: Instant?) =
        list(
                "floor_feed",
                FloorItem.serializer(),
                "who" to of?.let(::key),
                "following" to following,
                "before" to before?.toEpochMilli(),
            )
            .map(::safe)

    override suspend fun thread(ref: FloorItem.Ref): FloorThread? {
        val answer = call("floor_item", "kind" to ref.kind.key, "id" to key(ref.id))
        return answer.read { all ->
            if (all is JsonNull) null
            else
                FloorThread(
                    safe(form.decodeFromJsonElement(FloorItem.serializer(), all.jsonObject.getValue("item"))),
                    readable(all.jsonObject.getValue("replies"), FloorReply.serializer()).map {
                        it.copy(photo = ours(it.photo))
                    },
                )
        }
    }

    override suspend fun props(ref: FloorItem.Ref, on: Boolean) {
        val (table, column) =
            if (ref.kind == FloorItem.Kind.Trade) "reactions" to "entry_id" else "post_reactions" to "post_id"
        if (on)
            write(
                "$table?on_conflict=$column,user_id",
                row(column to key(ref.id), "user_id" to mine, "type" to "props"),
                prefer = "resolution=merge-duplicates",
            )
        else write("$table?$column=eq.${key(ref.id)}&user_id=eq.$mine", method = "DELETE")
    }

    override suspend fun post(body: String, picture: ByteArray?) {
        val address = picture?.let { upload(it, "charts/posts/$mine/${UUID.randomUUID()}.jpg") }
        write("posts", row("user_id" to mine, "body" to body, "media_url" to address))
    }

    override suspend fun remove(ref: FloorItem.Ref) {
        if (ref.kind == FloorItem.Kind.Trade) share(ref.id, false)
        else write("posts?id=eq.${key(ref.id)}", method = "DELETE")
    }

    override suspend fun share(trade: String, on: Boolean) =
        write("entries?id=eq.${key(trade)}&user_id=eq.$mine", row("is_public" to on), "PATCH")

    override suspend fun reply(to: FloorItem.Ref, body: String) =
        if (to.kind == FloorItem.Kind.Trade)
            write("comments", row("entry_id" to key(to.id), "user_id" to mine, "body" to body))
        else write("post_comments", row("post_id" to key(to.id), "user_id" to mine, "body" to body))

    override suspend fun callOut(trade: String, what: Callout, body: String) =
        write("callout_threads", row("entry_id" to key(trade), "user_id" to mine, "reason" to what.key, "body" to body))

    override suspend fun answer(callout: String, body: String) =
        write("callout_replies", row("thread_id" to key(callout), "user_id" to mine, "body" to body))

    override suspend fun remove(reply: FloorReply) {
        val table =
            when (reply.kind) {
                FloorReply.Kind.Comment -> "comments"
                FloorReply.Kind.PostComment -> "post_comments"
                FloorReply.Kind.Callout -> "callout_threads"
                FloorReply.Kind.CalloutReply -> "callout_replies"
            }
        write("$table?id=eq.${key(reply.id)}", method = "DELETE")
    }

    override suspend fun person(id: String) =
        one("floor_person", FloorPerson.serializer(), "who" to key(id))?.let { it.copy(photo = ours(it.photo)) }

    override suspend fun following() =
        sync
            .ask { server, session ->
                server.ask("rest/v1/follows?select=following_id&follower_id=eq.$mine", null, session, "GET")
            }
            .read { it.jsonArray.size }

    override suspend fun people(search: String, relation: Relation) =
        list("floor_people", FloorPerson.serializer(), "search" to search, "relation" to relation.key).map {
            it.copy(photo = ours(it.photo))
        }

    override suspend fun follow(id: String, on: Boolean) =
        if (on)
            write(
                "follows?on_conflict=follower_id,following_id",
                row("follower_id" to mine, "following_id" to key(id)),
                prefer = "resolution=ignore-duplicates",
            )
        else write("follows?follower_id=eq.$mine&following_id=eq.${key(id)}", method = "DELETE")

    override suspend fun block(id: String, on: Boolean) =
        if (on)
            write(
                "blocks?on_conflict=blocker_id,blocked_id",
                row("blocked_id" to key(id)),
                prefer = "resolution=ignore-duplicates",
            )
        else write("blocks?blocked_id=eq.${key(id)}", method = "DELETE")

    override suspend fun report(what: Reported, reason: ReportReason) {
        // Reporting the same thing twice is fine.
        try {
            write("reports", row("kind" to what.kind, "target_id" to key(what.id), "reason" to reason.key))
        } catch (twice: Server.Failure.TurnedDown) {
            if (twice.status != 409) throw twice
        }
    }

    override suspend fun save(me: FloorMe) =
        write(
            "profiles?id=eq.$mine",
            JsonObject(
                row("username" to me.name, "bio" to me.bio) +
                    ("trading_categories" to JsonArray(me.markets.map(::JsonPrimitive)))
            ),
            "PATCH",
        )

    override suspend fun save(photo: ByteArray) {
        val address = upload(photo, "avatars/$mine/avatar-${System.currentTimeMillis() / 1000}.jpg")
        write("profiles?id=eq.$mine", row("avatar_url" to address), "PATCH")
    }

    override suspend fun chats() =
        list("floor_chats", FloorChat.serializer()).map { chat ->
            chat.copy(people = chat.people.map { it.copy(photo = ours(it.photo)) })
        }

    override suspend fun messages(chat: String, since: Instant?) =
        list("floor_messages", FloorMessage.serializer(), "room" to key(chat), "since" to since?.toEpochMilli())

    override suspend fun send(body: String, chat: String) =
        one("floor_say", FloorMessage.serializer(), "room" to key(chat), "body" to body)
            ?: throw Server.Failure.Unreadable()

    override suspend fun chatWith(person: String) =
        call("open_chat", "peer" to key(person)).read { it.jsonPrimitive.content }

    override suspend fun group(title: String, people: List<String>) =
        ask(
                "rest/v1/rpc/open_group",
                JsonObject(row("title" to title) + ("people" to JsonArray(people.map { JsonPrimitive(key(it)) }))),
            )
            .read { it.jsonPrimitive.content }

    override suspend fun take(person: String, outOf: String) =
        write("live_room_members?room_id=eq.${key(outOf)}&user_id=eq.${key(person)}", method = "DELETE")

    override suspend fun picture(address: String) = ours(address)?.let { Server.picture(it) }

    // Asking

    internal val mine
        get() = sync.user?.let(::key) ?: throw Server.Failure.Refused()

    /** The phone writes ids in capitals and the database doesn't. */
    internal fun key(id: String) = id.lowercase(Locale.ROOT)

    internal fun row(vararg values: Pair<String, Any?>) =
        JsonObject(
            buildMap {
                for ((name, value) in values) when (value) {
                    null -> {}
                    is Boolean -> put(name, JsonPrimitive(value))
                    is Number -> put(name, JsonPrimitive(value))
                    else -> put(name, JsonPrimitive(value.toString()))
                }
            }
        )

    private suspend fun ask(path: String, body: JsonObject) = sync.ask { server, session ->
        server.ask(path, body.toString(), session)
    }

    internal suspend fun call(function: String, vararg arguments: Pair<String, Any?>) =
        ask("rest/v1/rpc/$function", row(*arguments))

    internal suspend fun <T> one(function: String, form: KSerializer<T>, vararg arguments: Pair<String, Any?>): T? =
        call(function, *arguments).read {
            if (it is JsonNull) null else LiveFloorService.form.decodeFromJsonElement(form, it)
        }

    internal suspend fun <T> list(
        function: String,
        form: KSerializer<T>,
        vararg arguments: Pair<String, Any?>,
    ): List<T> = call(function, *arguments).read { readable(it, form) }

    /** Nothing is asked back, because not everything that can be written can be read. */
    internal suspend fun write(path: String, row: JsonObject? = null, method: String = "POST", prefer: String? = null) {
        val wishes = listOfNotNull(prefer, "return=minimal").joinToString(",")
        sync.ask { server, session -> server.ask("rest/v1/$path", row?.toString(), session, method, wishes) }
    }

    /** Where the picture can be seen from then on. */
    private suspend fun upload(picture: ByteArray, path: String): String = sync.ask { server, session ->
        server.upload(picture, "storage/v1/object/$path", session)
        "${server.pictures}$path"
    }

    // Reading

    /**
     * Only pictures kept on our own server are loaded. An old post can hold a link to anywhere, and loading it would
     * tell that place who is looking.
     */
    internal fun ours(address: String?) = address?.takeIf { server ->
        sync.server?.let { server.startsWith(it.pictures) } == true && ".." !in server
    }

    private fun safe(item: FloorItem) = item.copy(photo = ours(item.photo), picture = ours(item.picture))

    private companion object {
        /** An empty field that this app always wants something in gets its default. */
        val form = Json {
            ignoreUnknownKeys = true
            coerceInputValues = true
        }

        /**
         * Leaves out what this version of the app can't read, so one new kind of thing doesn't empty the whole list.
         */
        fun <T> readable(list: JsonElement, form: KSerializer<T>): List<T> =
            if (list is JsonNull) emptyList()
            else
                list.jsonArray.mapNotNull {
                    try {
                        LiveFloorService.form.decodeFromJsonElement(form, it)
                    } catch (_: IllegalArgumentException) {
                        null
                    }
                }
    }
}

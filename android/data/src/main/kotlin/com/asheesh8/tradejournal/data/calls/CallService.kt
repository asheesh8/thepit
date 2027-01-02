package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.LiveFloorService
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.mine
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** What a call asks of ThePit's server: the real one, or a made-up one for trying the app out. */
interface CallService {
    /** Looks a room up, and doesn't believe what an invitation says about it. Null when I'm not in it. */
    suspend fun findRoom(id: String): CallRoom?

    /** Calls are between people who follow each other. The server keeps to that too. */
    suspend fun doWeFollowEachOther(person: String): Boolean

    /** The people I blocked. */
    suspend fun findBlocked(): Set<String>

    /** Ways through strict networks, when the server has a relay. */
    suspend fun findRoutes(): List<CallRoute>

    /** Rings someone who has the website or the app open. */
    suspend fun ring(person: String, room: CallRoom)

    /** Writes in the chat that a call started. That also rings a phone whose app is closed. */
    suspend fun announce(room: CallRoom)

    suspend fun sendNotes(notes: String, room: CallRoom)

    /** The notes a group keeps together. The website keeps them in the same place. */
    suspend fun loadSharedNotes(room: String): String

    /** Saves them, unless someone else did since I opened them. Then nothing is saved, and theirs comes back. */
    suspend fun saveSharedNotes(new: String, old: String, room: String): String?
}

class LiveCalls(private val sync: Sync, private val floor: LiveFloorService) : CallService {
    @Serializable
    private data class Profile(
        val username: String,
        @SerialName("avatar_url") val photo: String? = null,
    )

    @Serializable
    private data class Room(
        val title: String,
        @SerialName("room_type") val type: String,
        @SerialName("host_id") val hostId: String,
        @SerialName("dm_peer_id") val peerId: String? = null,
        val host: Profile? = null,
        val peer: Profile? = null,
    )

    @Serializable private data class Follow(@SerialName("follower_id") val follower: String)

    @Serializable private data class Block(@SerialName("blocked_id") val person: String)

    @Serializable private data class Notes(val notes: String)

    @Serializable private data class Routes(val iceServers: List<Route>)

    @Serializable
    private data class Route(
        val urls: List<String>,
        val username: String? = null,
        val credential: String? = null,
    )

    override suspend fun findRoom(id: String): CallRoom? {
        // The id comes out of an invitation, and goes into an address.
        val room =
            try {
                UUID.fromString(id).toString()
            } catch (_: IllegalArgumentException) {
                return null
            }
        val host = "host:profiles!live_rooms_host_id_fkey(username,avatar_url)"
        val peer = "peer:profiles!live_rooms_dm_peer_id_fkey(username,avatar_url)"
        val query = "live_rooms?id=eq.$room&select=title,room_type,host_id,dm_peer_id,$host,$peer"
        val found = list<Room>(query).firstOrNull() ?: return null
        if (found.type != "dm") return CallRoom(room, found.title, isGroup = true)
        val isMine = found.hostId == floor.mine
        if (!isMine && found.peerId != floor.mine) return null
        val profile = if (isMine) found.peer else found.host
        val other = (if (isMine) found.peerId else found.hostId) ?: return CallRoom(room, "someone")
        val name = profile?.username ?: "someone"
        return CallRoom(room, name, people = listOf(FloorChat.Who(other, name, floor.ours(profile?.photo))))
    }

    override suspend fun doWeFollowEachOther(person: String): Boolean {
        val me = floor.mine
        val other = floor.key(person)
        val either = "and(follower_id.eq.$me,following_id.eq.$other),and(follower_id.eq.$other,following_id.eq.$me)"
        return list<Follow>("follows?or=($either)&select=follower_id").distinct().size == 2
    }

    override suspend fun findBlocked() =
        list<Block>("blocks?blocker_id=eq.${floor.mine}&select=blocked_id").mapTo(mutableSetOf()) { it.person }

    override suspend fun findRoutes(): List<CallRoute> {
        val answer = sync.ask { server, session -> server.ask("functions/v1/call-routes", "{}", session) }
        val routes = decode<Routes>(answer).iceServers
        return routes.map { CallRoute(it.urls, it.username, it.credential) }.ifEmpty { CallRoute.free }
    }

    override suspend fun ring(person: String, room: CallRoom) {
        val name = "@" + findMyName()
        val invitation = buildJsonObject {
            put("kind", "call-invite")
            put("from", floor.mine)
            put("callerName", name)
            put("title", name)
            put("roomId", floor.key(room.id))
            put("sent_at", Instant.now().toString())
        }
        val message = buildJsonObject {
            put("topic", "user-calls-${floor.key(person)}")
            put("event", "call-invite")
            put("payload", invitation)
            put("private", true)
        }
        val messages = buildJsonObject { put("messages", JsonArray(listOf(message))) }.toString()
        sync.ask { server, session -> server.ask("realtime/v1/api/broadcast", messages, session) }
    }

    override suspend fun announce(room: CallRoom) = say(CallWords.startedBy(findMyName()), room)

    override suspend fun sendNotes(notes: String, room: CallRoom) = say(CallWords.fromNotes(notes), room)

    override suspend fun loadSharedNotes(room: String): String {
        val found = list<Notes>("live_rooms?id=eq.${floor.key(room)}&select=notes").firstOrNull()
        return found?.notes ?: throw Server.Failure.NotThere()
    }

    override suspend fun saveSharedNotes(new: String, old: String, room: String): String? {
        val now = loadSharedNotes(room)
        if (now != old) return now
        floor.write("live_rooms?id=eq.${floor.key(room)}", floor.row("notes" to new), "PATCH")
        // The database leaves it alone without a word when I'm not allowed.
        if (loadSharedNotes(room) != new) throw Server.Failure.Refused()
        return null
    }

    private suspend fun say(message: String, room: CallRoom) =
        floor.write(
            "live_room_messages",
            floor.row("room_id" to floor.key(room.id), "user_id" to floor.mine, "body" to message),
        )

    private suspend fun findMyName() =
        list<Profile>("profiles?id=eq.${floor.mine}&select=username").firstOrNull()?.username ?: "someone"

    private suspend inline fun <reified T> list(query: String): List<T> =
        decode(sync.ask { server, session -> server.ask("rest/v1/$query", null, session, "GET") })

    private inline fun <reified T> decode(answer: String): T =
        try {
            json.decodeFromString<T>(answer)
        } catch (_: IllegalArgumentException) {
            throw Server.Failure.Unreadable()
        }
}

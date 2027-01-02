package com.asheesh8.tradejournal.data.calls

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** One topic the phone listens to over the live line, such as a call. */
class LiveTopic internal constructor(val name: String) {
    /** Who to say is here. Null only listens. */
    internal var me: String? = null
    internal var joinedAs = ""
    var isJoined = false
        internal set

    /** The server said no: this trader has no business here. */
    var isRefused = false
        internal set

    /** What was said before the topic was joined, in order. */
    internal var waiting = emptyList<Pair<String, JsonObject>>()

    /** Everyone here. One person can be here from two phones, so each connection counts. */
    private val connections = mutableMapOf<String, MutableMap<String, String>>()
    var people = emptySet<String>()
        private set

    /** Done once the server has said who is here. */
    private val firstLook = CompletableDeferred<Unit>()

    /** Waits until it's known who is here, but not for long. */
    suspend fun findPeople(): Set<String> {
        withTimeoutOrNull(LONGEST_LOOK) { firstLook.await() }
        return people
    }

    var onEvent: (name: String, payload: JsonObject) -> Unit = { _, _ -> }
    var onPeople: (Set<String>) -> Unit = {}
    var onJoined: () -> Unit = {}
    var onRefused: () -> Unit = {}

    internal fun forgetListeners() {
        onEvent = { _, _ -> }
        onPeople = {}
        onJoined = {}
        onRefused = {}
    }

    internal fun setPeople(payload: JsonObject) {
        connections.clear()
        addConnections(payload)
        countPeople()
        firstLook.complete(Unit)
    }

    internal fun changePeople(payload: JsonObject) {
        addConnections(payload["joins"] as? JsonObject)
        for ((key, left) in readConnections(payload["leaves"] as? JsonObject)) {
            connections[key]?.keys?.removeAll(left.keys)
        }
        countPeople()
    }

    private fun addConnections(payload: JsonObject?) {
        for ((key, new) in readConnections(payload)) {
            connections.getOrPut(key) { mutableMapOf() }.putAll(new)
        }
    }

    private fun countPeople() {
        people = connections.values.flatMapTo(mutableSetOf()) { it.values }
        onPeople(people)
    }

    private fun readConnections(payload: JsonObject?): Map<String, Map<String, String>> =
        payload.orEmpty().mapValues { (_, entry) ->
            val metas = (entry as? JsonObject)?.get("metas") as? JsonArray
            metas.orEmpty().filterIsInstance<JsonObject>().mapNotNull(::readConnection).toMap()
        }

    private fun readConnection(meta: JsonObject): Pair<String, String>? {
        val connection = meta.text("phx_ref") ?: return null
        val person = meta.text("user_id") ?: return null
        return connection to person.lowercase()
    }

    private companion object {
        /** In milliseconds. */
        const val LONGEST_LOOK = 3000L
    }
}

internal fun JsonObject.text(name: String) = (get(name) as? JsonPrimitive)?.contentOrNull

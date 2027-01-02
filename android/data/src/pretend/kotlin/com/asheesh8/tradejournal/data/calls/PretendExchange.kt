package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.rules.json
import java.io.IOException
import kotlinx.coroutines.channels.Channel
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

/**
 * Stands in for Supabase Realtime, for tests and for trying the app out without a server. Every line that dials it
 * hears the others.
 */
class PretendExchange {
    /** Lines may speak from different threads, and like the real one it hears them one after another. */
    private val turn = Any()

    private class Visitor(val line: Line, val ref: String) {
        var person: String? = null
    }

    private val rooms = mutableMapOf<String, MutableList<Visitor>>()
    private val lines = mutableListOf<Line>()

    /** Topics that turn everyone away. */
    val closedTopics = mutableSetOf<String>()

    fun dial(): LiveSocket = synchronized(turn) { Line().also(lines::add) }

    /** Pulls the plug on every line at once. */
    fun cutEveryLine() = synchronized(turn) { lines.toList().forEach(Line::close) }

    private inner class Line : LiveSocket {
        private val heard = Channel<String>(Channel.UNLIMITED)

        override fun send(text: String) = synchronized(turn) { answer(this, Json.parse(text)) }

        override suspend fun receive() = heard.receive()

        override fun close() {
            synchronized(turn) {
                lines -= this
                for (topic in rooms.keys.toList()) leave(this, topic)
            }
            heard.close(IOException("Cut"))
        }

        fun tell(topic: String, event: String, payload: JsonObject, ref: String? = null) {
            val message = buildJsonObject {
                put("topic", topic)
                put("event", event)
                put("payload", payload)
                if (ref != null) put("ref", ref)
            }
            heard.trySend(message.toString())
        }
    }

    private object Json {
        fun parse(text: String) = json.parseToJsonElement(text).jsonObject

        fun word(from: JsonObject, name: String) = (from[name] as? JsonPrimitive)?.contentOrNull
    }

    private fun answer(line: Line, message: JsonObject) {
        val topic = Json.word(message, "topic") ?: return
        val payload = message["payload"] as? JsonObject ?: JsonObject(emptyMap())
        val ref = Json.word(message, "ref")
        when (Json.word(message, "event")) {
            "heartbeat" -> line.tell(topic, "phx_reply", status("ok"), ref)
            "phx_join" -> join(line, topic, ref.orEmpty())
            "phx_leave" -> leave(line, topic)
            "presence" -> changePresence(line, topic, payload)
            "broadcast" ->
                for (visitor in rooms[topic].orEmpty()) {
                    if (visitor.line !== line) visitor.line.tell(topic, "broadcast", payload)
                }
        }
    }

    private fun status(status: String) = buildJsonObject { put("status", status) }

    private fun join(line: Line, topic: String, ref: String) {
        if (topic.removePrefix("realtime:") in closedTopics) {
            return line.tell(topic, "phx_reply", status("error"), ref)
        }
        val visitors = rooms.getOrPut(topic) { mutableListOf() }
        visitors += Visitor(line, ref)
        line.tell(topic, "phx_reply", status("ok"), ref)
        line.tell(topic, "presence_state", describe(visitors))
    }

    private fun leave(line: Line, topic: String) {
        val visitors = rooms[topic] ?: return
        val visitor = visitors.find { it.line === line } ?: return
        visitors -= visitor
        tellEveryone(topic, "leaves", visitor)
    }

    private fun changePresence(line: Line, topic: String, payload: JsonObject) {
        val visitor = rooms[topic]?.find { it.line === line } ?: return
        if (Json.word(payload, "event") == "track") {
            visitor.person = (payload["payload"] as? JsonObject)?.let { Json.word(it, "user_id") }
            tellEveryone(topic, "joins", visitor)
        } else {
            tellEveryone(topic, "leaves", visitor)
            visitor.person = null
        }
    }

    private fun tellEveryone(topic: String, change: String, visitor: Visitor) {
        if (visitor.person == null) return
        val difference = buildJsonObject {
            putJsonObject("joins") {}
            putJsonObject("leaves") {}
            put(change, describe(listOf(visitor)))
        }
        for (other in rooms[topic].orEmpty()) other.line.tell(topic, "presence_diff", difference)
    }

    /** The way Realtime writes down who is here. */
    private fun describe(visitors: List<Visitor>) = buildJsonObject {
        for (visitor in visitors) {
            val person = visitor.person ?: continue
            val meta = buildJsonObject {
                put("phx_ref", visitor.hashCode().toString())
                put("user_id", person)
            }
            putJsonObject(visitor.hashCode().toString()) { put("metas", JsonArray(listOf(meta))) }
        }
    }
}

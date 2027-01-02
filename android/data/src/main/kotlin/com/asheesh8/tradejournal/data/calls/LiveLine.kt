package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.json
import java.io.IOException
import java.net.URLEncoder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

/**
 * The live line to ThePit's server: call signals, and who is in a call. It speaks to Supabase Realtime the way the
 * website does, and gets itself back after a lost connection. Everything here is called from one thread, the one
 * [scope] runs on.
 */
class LiveLine(
    private val server: Server,
    private val scope: CoroutineScope,
    private val beatMillis: Long = 20_000,
    private val dial: suspend (address: String) -> LiveSocket = LiveSocket::overTheNetwork,
    /** A sign-in that is still good. */
    private val findToken: suspend () -> String,
) {
    private var topics = emptyList<LiveTopic>()
    private var socket: LiveSocket? = null
    private var running: Job? = null
    private var heart: Job? = null
    private var sentToken = ""
    private var count = 0

    /** The heartbeat the server hasn't answered yet. */
    private var unanswered: String? = null
    val isConnected
        get() = socket != null

    // Topics

    fun join(name: String): LiveTopic {
        val topic = LiveTopic(name)
        topics = topics + topic
        if (isConnected) knock(topic) else start()
        return topic
    }

    /** Goes from only listening to being there, where others can see it. */
    fun appear(me: String, topic: LiveTopic) {
        topic.me = me
        if (topic.isJoined) track(topic)
    }

    fun leave(topic: LiveTopic) {
        if (topic !in topics) return
        topics = topics - topic
        topic.forgetListeners()
        if (isConnected && topic.joinedAs.isNotEmpty()) sayGoodbye(topic)
        topic.isJoined = false
        if (topics.isEmpty()) stopSoon()
    }

    private fun sayGoodbye(topic: LiveTopic) {
        if (topic.me != null) push(topic, "presence", presence("untrack"))
        push(topic, "phx_leave", JsonObject(emptyMap()))
    }

    /** The goodbye is given a moment to get out first. */
    private fun stopSoon() {
        scope.launch {
            delay(1000)
            if (topics.isEmpty()) stop()
        }
    }

    /** Tells everyone on the topic. Held until the topic is joined, in order. */
    fun tell(topic: LiveTopic, event: String, payload: JsonObject) {
        if (!topic.isJoined) {
            topic.waiting = topic.waiting + (event to payload)
            return
        }
        val message = buildJsonObject {
            put("type", "broadcast")
            put("event", event)
            put("payload", payload)
        }
        push(topic, "broadcast", message)
    }

    /** The phone woke up, or its network changed. A dead line is noticed now, and not at the next heartbeat. */
    fun check() {
        if (topics.isEmpty()) return
        if (isConnected) {
            scope.launch { beat() }
        } else {
            stop()
            start()
        }
    }

    // The line

    private fun start() {
        if (running != null) return
        running = scope.launch {
            var tries = 0
            while (topics.isNotEmpty()) {
                if (stayConnected()) tries = 0
                delay(PAUSES[tries.coerceAtMost(PAUSES.lastIndex)])
                tries++
            }
            running = null
        }
    }

    private fun stop() {
        running?.cancel()
        running = null
        hangUp()
    }

    /** Returns when the line drops. True if it was ever up. */
    private suspend fun stayConnected(): Boolean {
        val line = connect() ?: return false
        try {
            topics.forEach(::knock)
            while (true) hear(line.receive())
        } catch (_: IOException) {
            // The line dropped.
        }
        hangUp()
        return true
    }

    private suspend fun connect(): LiveSocket? {
        try {
            sentToken = findToken()
            socket = dial(server.liveAddress)
        } catch (_: IOException) {
            return null
        } catch (_: Server.Failure) {
            return null
        }
        unanswered = null
        heart = scope.launch {
            while (true) {
                delay(beatMillis)
                beat()
            }
        }
        return socket
    }

    private fun hangUp() {
        heart?.cancel()
        heart = null
        socket?.close()
        socket = null
        // People stay as they were, so a short drop doesn't look like everyone hung up.
        for (topic in topics) {
            topic.isJoined = false
            topic.joinedAs = ""
        }
    }

    private suspend fun beat() {
        // The last one was never answered, so nobody is there.
        if (unanswered != null) {
            socket?.close()
            return
        }
        renewToken()
        val number = "${++count}"
        unanswered = number
        val beat = buildJsonObject {
            put("topic", "phoenix")
            put("event", "heartbeat")
            putJsonObject("payload") {}
            put("ref", number)
        }
        socket?.send(beat.toString())
    }

    private suspend fun renewToken() {
        val new =
            try {
                findToken()
            } catch (stop: CancellationException) {
                throw stop
            } catch (_: Exception) {
                // The old one may still be good, and the next beat asks again.
                return
            }
        if (new == sentToken) return
        sentToken = new
        val message = buildJsonObject { put("access_token", new) }
        for (topic in topics) if (topic.isJoined) push(topic, "access_token", message)
    }

    // What is said

    /** Asks to come in. */
    private fun knock(topic: LiveTopic) {
        topic.joinedAs = "${++count}"
        topic.isJoined = false
        val question = buildJsonObject {
            putJsonObject("config") {
                putJsonObject("broadcast") {
                    put("ack", false)
                    put("self", false)
                }
                putJsonObject("presence") {
                    put("key", "")
                    put("enabled", true)
                }
                // The server's own rules say who may listen and who may speak.
                put("private", true)
            }
            put("access_token", sentToken)
        }
        push(topic, "phx_join", question)
    }

    private fun track(topic: LiveTopic) {
        push(topic, "presence", presence("track", topic.me ?: return))
    }

    private fun presence(event: String, me: String? = null) = buildJsonObject {
        put("type", "presence")
        put("event", event)
        if (me != null) putJsonObject("payload") { put("user_id", me) }
    }

    private fun push(topic: LiveTopic, event: String, payload: JsonObject) {
        val message = buildJsonObject {
            put("topic", PREFIX + topic.name)
            put("event", event)
            put("payload", payload)
            put("ref", if (event == "phx_join") topic.joinedAs else "${++count}")
            put("join_ref", topic.joinedAs)
        }
        socket?.send(message.toString())
    }

    // What is heard

    private fun hear(text: String) {
        val message =
            try {
                json.parseToJsonElement(text) as? JsonObject ?: return
            } catch (_: IllegalArgumentException) {
                return
            }
        if (message.text("topic") == "phoenix") {
            if (message.text("ref") == unanswered) unanswered = null
            return
        }
        val topic = topics.find { PREFIX + it.name == message.text("topic") } ?: return
        val payload = message["payload"] as? JsonObject ?: JsonObject(emptyMap())
        when (message.text("event")) {
            "phx_reply" -> if (message.text("ref") == topic.joinedAs) letIn(topic, payload)
            "broadcast" -> hearEvent(topic, payload)
            "presence_state" -> topic.setPeople(payload)
            "presence_diff" -> topic.changePeople(payload)
            "phx_error",
            "phx_close" -> comeBack(topic, message.text("join_ref") ?: message.text("ref"))
        }
    }

    private fun hearEvent(topic: LiveTopic, payload: JsonObject) {
        val name = payload.text("event") ?: return
        topic.onEvent(name, payload["payload"] as? JsonObject ?: JsonObject(emptyMap()))
    }

    private fun letIn(topic: LiveTopic, answer: JsonObject) {
        if (topic.isJoined) return
        if (answer.text("status") != "ok") {
            topic.isRefused = true
            topic.onRefused()
            return
        }
        topic.isJoined = true
        topic.isRefused = false
        val waiting = topic.waiting
        topic.waiting = emptyList()
        for ((event, payload) in waiting) tell(topic, event, payload)
        // What a call says as it enters goes out before the others see it there.
        topic.onJoined()
        track(topic)
    }

    /** The server dropped this topic. Asks again, unless this is the end of an older visit. */
    private fun comeBack(topic: LiveTopic, visit: String?) {
        if (visit != topic.joinedAs) return
        topic.isJoined = false
        scope.launch {
            delay(1000)
            if (isConnected && topic in topics && !topic.isJoined) knock(topic)
        }
    }

    private companion object {
        const val PREFIX = "realtime:"

        /** How long to wait before each new try, in milliseconds. */
        val PAUSES = listOf(1000L, 2000L, 5000L, 10_000L)
    }
}

/** Where the live line is answered. */
private val Server.liveAddress: String
    get() {
        val apiKey = URLEncoder.encode(key, "UTF-8")
        val root = address.trimEnd('/').replaceFirst("http", "ws")
        return "$root/realtime/v1/websocket?apikey=$apiKey&vsn=1.0.0"
    }

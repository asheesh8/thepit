package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put

/** What one end of a connection can do, in WebRTC's own words. */
data class CallSession(val type: String, val sdp: String) {
    /** The fingerprint line, which stays the same for as long as the connection does. */
    val key: String
        get() = sdp.lineSequence().firstOrNull { it.startsWith("a=fingerprint:") }?.trim().orEmpty()
}

/** One way to reach a phone. WebRTC finds these while the call is starting. */
data class CallCandidate(val text: String, val mid: String?, val line: Int)

/**
 * What the two ends of a call say to each other, in the website's own words, so a phone can call a
 * browser.
 */
data class CallSignal(
    val from: String,
    /** Null is for everyone in the call. */
    val to: String?,
    val body: Body,
) {
    sealed interface Body

    data object Ready : Body

    data object Left : Body

    data class Offer(val session: CallSession) : Body

    data class Answer(val session: CallSession) : Body

    data class Candidate(val candidate: CallCandidate) : Body

    data class ScreenStarted(val stream: String) : Body

    data class ScreenStopped(val stream: String) : Body

    fun toJson(now: Instant = Instant.now()): JsonObject = buildJsonObject {
        put("from", from)
        put("sent_at", now.toString())
        if (to != null) put("to", to)
        put("kind", body.kind)
        body.toJson()?.let { put("data", it) }
    }

    companion object {
        /** Null for words this version doesn't know. */
        fun read(payload: JsonObject): CallSignal? {
            val from = payload.text("from")?.lowercase() ?: return null
            val data = payload["data"] as? JsonObject ?: JsonObject(emptyMap())
            val body = readBody(payload.text("kind"), data) ?: return null
            return CallSignal(from, payload.text("to")?.lowercase(), body)
        }
    }
}

private val CallSignal.Body.kind: String
    get() =
        when (this) {
            CallSignal.Ready -> "peer-ready"
            CallSignal.Left -> "peer-left"
            is CallSignal.Offer -> "offer"
            is CallSignal.Answer -> "answer"
            is CallSignal.Candidate -> "ice-candidate"
            is CallSignal.ScreenStarted -> "screen-start"
            is CallSignal.ScreenStopped -> "screen-stop"
        }

private fun CallSignal.Body.toJson(): JsonObject? =
    when (this) {
        CallSignal.Ready,
        CallSignal.Left -> null
        is CallSignal.Offer -> session.toJson()
        is CallSignal.Answer -> session.toJson()
        is CallSignal.Candidate -> candidate.toJson()
        is CallSignal.ScreenStarted -> streamJson(stream)
        is CallSignal.ScreenStopped -> streamJson(stream)
    }

private fun CallSession.toJson() = buildJsonObject {
    put("type", type)
    put("sdp", sdp)
}

private fun CallCandidate.toJson() = buildJsonObject {
    put("candidate", text)
    put("sdpMid", mid?.let(::JsonPrimitive) ?: JsonNull)
    put("sdpMLineIndex", line)
}

private fun streamJson(stream: String) = buildJsonObject { put("streamId", stream) }

private fun readBody(kind: String?, data: JsonObject): CallSignal.Body? =
    when (kind) {
        "peer-ready" -> CallSignal.Ready
        "peer-left" -> CallSignal.Left
        "offer" -> readSession(data)?.let(CallSignal::Offer)
        "answer" -> readSession(data)?.let(CallSignal::Answer)
        "ice-candidate" -> readCandidate(data)?.let(CallSignal::Candidate)
        "screen-start" -> data.text("streamId")?.let(CallSignal::ScreenStarted)
        "screen-stop" -> data.text("streamId")?.let(CallSignal::ScreenStopped)
        else -> null
    }

private fun readSession(data: JsonObject): CallSession? {
    return CallSession(data.text("type") ?: return null, data.text("sdp") ?: return null)
}

private fun readCandidate(data: JsonObject): CallCandidate? {
    val line = (data["sdpMLineIndex"] as? JsonPrimitive)?.intOrNull ?: 0
    return CallCandidate(data.text("candidate") ?: return null, data.text("sdpMid"), line)
}

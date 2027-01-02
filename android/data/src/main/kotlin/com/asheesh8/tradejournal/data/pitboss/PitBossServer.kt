package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.data.calls.text
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** The AI can take a while, so this waits longer than other requests. */
private const val PATIENCE_MILLIS = 60_000

/** Asks ThePit's server, which holds the AI key. The app never has it. */
internal suspend fun Server.askPitBoss(
    kind: String,
    words: String,
    session: Server.Session,
): BossAnswer {
    val body = JsonObject(mapOf("about" to JsonPrimitive(kind), "words" to JsonPrimitive(words))).toString()
    val answer = post("functions/v1/pit-boss", body, session, PATIENCE_MILLIS)
    return when (answer.status) {
        200 -> readAnswer(answer.body)
        401 -> throw Server.Failure.Refused()
        else -> throw Server.Failure.TurnedDown(answer.status)
    }
}

private fun readAnswer(body: String): BossAnswer {
    val answer =
        try {
            json.decodeFromString(BossAnswer.serializer(), body)
        } catch (_: IllegalArgumentException) {
            throw Server.Failure.Unreadable()
        }
    if (answer.text.isBlank()) throw Server.Failure.Unreadable()
    return answer
}

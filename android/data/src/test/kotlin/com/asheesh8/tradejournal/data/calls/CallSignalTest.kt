package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.rules.json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

class CallSignalTest {
    private fun read(text: String) = CallSignal.read(json.parseToJsonElement(text).jsonObject)

    /** Written down from what the website sends. */
    @Test
    fun readsTheWebsitesWords() {
        val offer =
            """{"kind":"offer","from":"A1","to":"B2","data":{"type":"offer","sdp":"v=0\r\na=fingerprint:sha-256 AB\r\n"},"sent_at":"2027-01-01T00:00:00Z"}"""
        val signal = read(offer)
        assertEquals("a1" to "b2", signal?.from to signal?.to)
        assertEquals("a=fingerprint:sha-256 AB", (signal?.body as CallSignal.Offer).session.key)

        val candidate =
            """{"kind":"ice-candidate","from":"a","to":"b","data":{"candidate":"candidate:1","sdpMid":"0","sdpMLineIndex":0,"usernameFragment":"x"}}"""
        val expected = CallSignal.Candidate(CallCandidate("candidate:1", "0", 0))
        assertEquals(expected, read(candidate)?.body)
        assertEquals(CallSignal.Ready, read("""{"kind":"peer-ready","from":"a"}""")?.body)
    }

    @Test
    fun leavesOutWhatItDoesNotKnow() {
        assertNull(read("""{"kind":"dance","from":"a"}"""))
        assertNull(read("""{"kind":"offer","from":"a","data":{"type":"offer"}}"""))
        assertNull(read("""{"kind":"peer-ready"}"""))
        assertNull(CallSignal.read(JsonObject(emptyMap())))
    }

    @Test
    fun readsBackWhatItWrites() {
        val session = CallSession("answer", "a=fingerprint:x")
        val bodies =
            listOf(
                CallSignal.Ready,
                CallSignal.Left,
                CallSignal.Offer(session.copy(type = "offer")),
                CallSignal.Answer(session),
                CallSignal.Candidate(CallCandidate("candidate:1", null, 2)),
                CallSignal.ScreenStarted("s"),
                CallSignal.ScreenStopped("s"),
            )
        for (body in bodies) {
            val signal = CallSignal("a", "b", body)
            assertEquals(signal, CallSignal.read(signal.toJson()))
        }
    }

    @Test
    fun namesACallInTheChat() {
        assertEquals("started a call", CallWords.shorten(CallWords.startedBy("bo")))
        val notes = CallWords.fromNotes("Asia low 21,140")
        assertEquals("Asia low 21,140", CallWords.findNotes(notes))
        assertEquals("Call notes: Asia low 21,140", CallWords.shorten(notes))
        assertEquals("morning", CallWords.shorten("morning"))
    }
}

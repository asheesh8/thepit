package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Noticing that something was asked for before. */
class FeatureRequestTest {
    private val requests =
        listOf("Filter my log by session", "Dark mode", "A widget for my stop").map {
            FeatureRequest(id = it, authorId = "", title = it, askedAt = Instant.EPOCH)
        }

    @Test
    fun findsTheOneWithTheSameWords() =
        assertEquals(
            "Filter my log by session",
            requests.findMostLike("to see my trades by session")?.title,
        )

    @Test
    fun wordsThatEveryoneUsesDoNotCount() = assertNull(requests.findMostLike("I want trading"))

    @Test
    fun aStatusThisVersionDoesNotKnowIsReadAsWaiting() {
        val form = kotlinx.serialization.json.Json { coerceInputValues = true }
        val sent =
            """{"owner":true,"needs":[{"id":"1","by":"2","title":"x","at":5,"status":"someday"}]}"""
        val list = form.decodeFromString(FeatureRequestList.serializer(), sent)
        assertEquals(RequestStatus.Waiting, list.requests.single().status)
    }
}

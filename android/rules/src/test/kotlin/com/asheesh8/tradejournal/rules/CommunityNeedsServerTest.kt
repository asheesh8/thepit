package com.asheesh8.tradejournal.rules

import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import org.junit.Assume

/**
 * Community Needs against a real database, including the ways people might try to get around its
 * rules.
 */
class CommunityNeedsServerTest : LocalFloor() {
    private val Trader.needs
        get() = floor.communityNeeds

    /** Asks as somebody, and finds the request again the way the app does. */
    private suspend fun ask(title: String, by: Trader, reason: String = ""): String {
        by.needs.ask(title, reason)
        return by.needs
            .loadRequests()
            .requests
            .first { it.authorId == by.id && it.title == title.trim() }
            .id
    }

    private suspend fun request(id: String, seenBy: Trader) =
        seenBy.needs.loadRequests().requests.firstOrNull { it.id == id }

    @Test
    fun everyoneHasOneVote() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val id = ask("  Filter my log by session ", ann, "My New York trades look worse.")

        val asked = assertNotNull(request(id, bo))
        assertEquals("Filter my log by session", asked.title)
        assertEquals("My New York trades look worse.", asked.reason)
        assertEquals(RequestStatus.Waiting, asked.status)
        assertEquals(1, asked.voteCount, "Whoever asks wants it")
        assertFalse(asked.hasMyVote)
        assertTrue(asked.authorName.startsWith("ann"))
        assertTrue(Duration.between(asked.askedAt, Instant.now()).abs().seconds < 60)

        repeat(3) { bo.needs.setVote(true, id) }
        val wanted = assertNotNull(request(id, bo))
        assertEquals(2, wanted.voteCount, "However often it is sent")
        assertTrue(wanted.hasMyVote)
        bo.needs.setVote(false, id)
        assertEquals(1, request(id, bo)?.voteCount)

        ann.needs.takeDown(id)
        assertNull(request(id, bo))
    }

    @Test
    fun onlyTheOwnerDecides() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val id = ask("A darker version", ann)
        assertFalse(ann.needs.loadRequests().isOwner)
        for (trader in listOf(ann, bo)) {
            // It may refuse or quietly do nothing. Only the status afterwards matters.
            try {
                trader.needs.setStatus(RequestStatus.Built, id)
            } catch (_: Server.Failure) {}
            assertEquals(RequestStatus.Waiting, request(id, ann)?.status)
        }
        bo.needs.takeDown(id)
        assertNotNull(request(id, ann), "Nobody takes down what someone else asked for")
        val owner = bo.person.send("rest/v1/app_admins", """{"user_id":"${bo.id}"}""")
        assertTrue(NOT_ALLOWED in owner, "Nobody can make themselves the owner")
    }

    @Test
    fun rudeEmptyAndLongRequestsAreRefused() = test {
        val ann = trader("ann")
        says(422) { ann.needs.ask("kys", "") }
        says(422) { ann.needs.ask("Fine", "k.y.s? no: KYS") }
        says(400) { ann.needs.ask("   ", "") }
        says(400) { ann.needs.ask("a".repeat(FeatureRequest.LONGEST_TITLE + 1), "") }
    }

    @Test
    fun tenWaitingRequestsIsTheMost() = test {
        Assume.assumeFalse("It stops at five a minute first", isNewer)
        val ann = trader("ann")
        for (number in 1..10) ann.needs.ask("Ask $number", "")
        says(412) { ann.needs.ask("One more", "") }
    }

    @Test
    fun aBlockHidesRequests() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val id = ask("Blocked from this", ann)
        ann.floor.block(bo.id, true)
        assertNull(request(id, bo))
        refused { bo.needs.setVote(true, id) }
    }

    @Test
    fun aReportHidesItFromWhoeverReportedIt() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val cy = trader("cy")
        val id = ask("Buy my signals", ann)
        bo.floor.report(Reported("need", id, ann.id, ""), ReportReason.selling)
        assertNull(request(id, bo))
        assertNotNull(request(id, cy))
        val gone = Reported("need", UUID.randomUUID().toString(), ann.id, "")
        says(404) { bo.floor.report(gone, ReportReason.other) }
    }
}

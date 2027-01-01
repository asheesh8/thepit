package com.asheesh8.tradejournal.rules

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonPrimitive

/**
 * Whys and links on people's pages against a real database, including the ways people might get
 * around its rules.
 */
class ProfileDetailsServerTest : LocalFloor() {
    private val Trader.details
        get() = floor.profileDetails

    private suspend fun links(of: Trader, seenBy: Trader) =
        assertNotNull(seenBy.details.loadDetails(of.id)).links

    private suspend fun addBook(by: Trader) =
        by.details.addLink("A book", "https://example.com", LinkCategory.Psychology, 0)

    @Test
    fun aWhyIsOnlyOnThePageOnceItIsPutThere() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val why = "to pay off the house"
        ann.phone.store.why = why
        ann.phone.settle()
        assertEquals("", bo.details.loadDetails(ann.id)?.why)
        val journal = ann.person.rows("journal_items")
        assertTrue(
            journal.none { "the house" in it.toString() },
            "It isn’t in the journal’s copy either",
        )

        ann.details.showWhy(why)
        assertEquals(why, bo.details.loadDetails(ann.id)?.why)
        val profile = ann.person.rows("profiles?id=eq.${ann.id}&select=goal_text").single()
        assertEquals(
            why,
            profile["goal_text"]?.jsonPrimitive?.content,
            "The website shows the same one",
        )
        ann.details.showWhy("")
        assertEquals("", bo.details.loadDetails(ann.id)?.why)
        says(422) { ann.details.showWhy("to kys") }
    }

    @Test
    fun linksKeepTheirOrder() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        ann.details.addLink(
            "Second",
            "https://www.youtube.com/watch?v=abc&t=1",
            LinkCategory.Mentorship,
            1,
        )
        ann.details.addLink("First", "https://example.com", LinkCategory.Other, 0)
        val found = links(ann, seenBy = bo)
        assertEquals(listOf("First", "Second"), found.map { it.title })
        assertEquals(listOf("example.com", "youtube.com"), found.map { it.siteName })
        assertEquals(LinkCategory.Mentorship, found.last().category)
    }

    @Test
    fun onlyTheirOwnerAddsOrRemovesLinks() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        addBook(ann)
        val link = links(ann, seenBy = bo).single()
        bo.details.removeLink(link.id)
        assertEquals(1, links(ann, seenBy = bo).size)
        val forged = """{"user_id":"${ann.id}","title":"x","url":"https://example.com"}"""
        assertTrue(NOT_ALLOWED in bo.person.send("rest/v1/resources", forged))
        ann.details.removeLink(link.id)
        assertTrue(links(ann, seenBy = bo).isEmpty())
    }

    @Test
    fun theServerTakesOnlyWebAddressesToo() = test {
        val ann = trader("ann")
        for (address in ResourceLinkTest.badAddresses) {
            val row = """{"user_id":"${ann.id}","title":"x","url":${JsonPrimitive(address)}}"""
            assertTrue(BREAKS_A_CHECK in ann.person.send("rest/v1/resources", row), address)
        }
    }

    @Test
    fun aBlockHidesThePage() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        addBook(ann)
        ann.floor.block(bo.id, true)
        assertNull(bo.details.loadDetails(ann.id))
        assertNull(ann.details.loadDetails(bo.id))
    }

    @Test
    fun aReportedLinkIsHiddenFromWhoeverReportedIt() = test {
        val ann = trader("ann")
        val bo = trader("bo")
        val cy = trader("cy")
        addBook(ann)
        val link = links(ann, seenBy = bo).single()
        bo.floor.report(Reported("resource", link.id, ann.id, ""), ReportReason.selling)
        assertTrue(links(ann, seenBy = bo).isEmpty())
        assertEquals(1, links(ann, seenBy = cy).size)
    }
}

package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.sync.Secrets
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Pit Boss against a stand-in server: what is asked, when, and what is kept. */
class PitBossTest {
    private val folder = Files.createTempDirectory("boss").toFile()
    private val asked = mutableListOf<Map<String, String>>()
    private val tokens = mutableListOf<String?>()
    private var answers = listOf(200 to CRITIQUE)
    private var during: suspend () -> Unit = {}
    private var isDown = false

    // Written once and opened again, because a brand new book never tidies.
    private val ledger =
        File(folder, "ledger.json").let { file ->
            Ledger(file).save()
            Ledger(file)
        }

    private fun makeBoss(isSignedIn: Boolean = true): PitBoss {
        val account = File(folder, "account.json")
        if (isSignedIn) account.writeText("""{"user":"ME","email":"a@example.com"}""") else account.delete()
        val secrets =
            object : Secrets {
                override fun read() = Server.Session("ME", "a@example.com", "old", "r", Long.MAX_VALUE)

                override fun save(value: Server.Session?) = true
            }
        val scope = CoroutineScope(kotlin.coroutines.EmptyCoroutineContext)
        val sync =
            Sync(
                Server("https://pit.example", "public", ::reply),
                account,
                secrets,
                CheckInStore(null),
                ledger,
                scope,
            )
        return PitBoss(File(folder, "pit-boss.json"), sync, ledger)
    }

    private suspend fun reply(request: Server.Request): Server.Answer {
        if (isDown) throw IOException()
        if ("token" in request.address) return Server.Answer(200, NEW_SESSION)
        assertEquals("https://pit.example/functions/v1/pit-boss", request.address)
        assertEquals("public", request.headers["apikey"])
        val body: JsonObject = json.parseToJsonElement(request.body!!).jsonObject
        asked += body.mapValues { (_, value) -> value.jsonPrimitive.content }
        tokens += request.headers["Authorization"]
        during()
        val (status, text) = answers.first()
        if (answers.size > 1) answers = answers.drop(1)
        return Server.Answer(status, text)
    }

    private fun logTrade(): BossSubject {
        val trade = Trade(result = -100, market = "MNQ")
        ledger.change { it.copy(trades = it.trades + trade) }
        return BossSubject.OneTrade(trade.id)
    }

    @Test
    fun nothingIsSentBeforeTheTraderAgrees() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        assertEquals(PitBoss.Trouble.CannotAnswer, boss.ask(trade, "I lost $100."))
        assertTrue(asked.isEmpty())

        boss.agree()
        assertNull(boss.ask(trade, "I lost $100."))

        // The words on the page and what kind of thing it is. Nothing else.
        assertEquals(listOf(mapOf("about" to "trade", "words" to "I lost $100.")), asked.toList())
        val critique = assertNotNull(boss.findCritique(trade))
        assertEquals("I lost $100.", critique.words)
        assertEquals("You chased it.", critique.parts?.verdict)
        // Nothing to praise, so there is no line about it.
        assertEquals(listOf("What happened"), critique.parts?.reasons?.map { it.first })
        val reopened = makeBoss()
        assertTrue(reopened.hasAgreed)
        assertEquals(critique, reopened.findCritique(trade))
    }

    @Test
    fun troubleIsSaidPlainly() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        boss.agree()
        val troubles =
            listOf(
                (429 to "{}") to PitBoss.Trouble.DoneForToday,
                (502 to "{}") to PitBoss.Trouble.CannotAnswer,
                (400 to "{}") to PitBoss.Trouble.CannotAnswer,
                (200 to "{}") to PitBoss.Trouble.CannotAnswer,
                (200 to """{"text":"  "}""") to PitBoss.Trouble.CannotAnswer,
                (200 to """{"text":"x","parts":{"verdict":"Half."}}""") to PitBoss.Trouble.CannotAnswer,
            )
        for ((answer, trouble) in troubles) {
            answers = listOf(answer)
            assertEquals(trouble, boss.ask(trade, "x"), "$answer")
            assertNull(boss.findCritique(trade))
            assertNull(boss.subjectBeingRead)
        }
        isDown = true
        assertEquals(PitBoss.Trouble.Offline, boss.ask(trade, "x"))
    }

    @Test
    fun tooManyWordsAreNeverSent() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        boss.agree()
        assertEquals(
            PitBoss.Trouble.CannotAnswer,
            boss.ask(trade, "x".repeat(PitBoss.CHARACTER_LIMIT + 1)),
        )
        assertTrue(asked.isEmpty())
    }

    @Test
    fun signedOutAsksNothing() = runBlocking {
        val boss = makeBoss(isSignedIn = false)
        val trade = logTrade()
        boss.agree()
        assertEquals(PitBoss.Trouble.SignedOut, boss.ask(trade, "x"))
        assertTrue(asked.isEmpty())
    }

    @Test
    fun anOldSignInIsRenewedOnce() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        boss.agree()
        answers = listOf(401 to "{}", 200 to """{"text":"Fine."}""")
        assertNull(boss.ask(trade, "x"))
        assertEquals(listOf<String?>("Bearer old", "Bearer new"), tokens.toList())
    }

    @Test
    fun anAnswerGoesWithItsTrade() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        boss.agree()
        boss.ask(trade, "x")
        boss.ask(BossSubject.OneDay(TradingDay.at()), "y")
        assertEquals(2, boss.critiques.size)
        assertEquals("day", asked.last()["about"])

        ledger.change { it.copy(trades = emptyList()) }
        boss.forgetDeletedSubjects()
        assertTrue(boss.critiques.isEmpty())

        // Removed while it was being read.
        val second = logTrade()
        during = { ledger.change { it.copy(trades = emptyList()) } }
        assertNull(boss.ask(second, "x"))
        assertTrue(boss.critiques.isEmpty())
    }

    @Test
    fun deletingWhileItReadsKeepsNothing() = runBlocking {
        val boss = makeBoss()
        val trade = logTrade()
        boss.agree()
        during = {
            // One at a time.
            assertEquals(PitBoss.Trouble.CannotAnswer, boss.ask(trade, "x"))
            boss.erase()
        }
        assertNull(boss.ask(trade, "x"))
        assertEquals(1, asked.size)
        assertFalse(boss.hasAgreed)
        assertTrue(boss.critiques.isEmpty())
        assertNull(boss.subjectBeingRead)
        assertFalse(makeBoss().hasAgreed)
    }

    /** Kind words instead of a critique get no headline of their own and no labels. */
    @Test
    fun aHelpPageOpensWithItsFirstSentence() {
        fun split(text: String) = Critique("x", text, Instant.EPOCH).openingAndRest
        assertEquals(
            "This matters more." to "You aren’t alone.\n\nTalk to someone.",
            split("**This matters more.** You aren’t alone.\n\nTalk to someone."),
        )
        assertEquals("You lost $1.5k today!" to "Rest.", split("You lost $1.5k today! Rest."))
        assertEquals("Rest now" to "", split("Rest now"))
        assertEquals("Please rest" to "Talk to someone.", split("Please rest\nTalk to someone."))
        val long = "on and ".repeat(20) + "on. Rest."
        assertEquals(null to long, split(long))
    }

    private companion object {
        const val CRITIQUE =
            """{"text":"You chased it.\n\nYou know better.\n\nWait.",""" +
                """"parts":{"verdict":"You chased it.","happened":"You know better.","next":"Wait."}}"""
        const val NEW_SESSION =
            """{"access_token":"new","refresh_token":"r2","expires_in":3600,""" +
                """"user":{"id":"ME","email":"a@example.com"}}"""
    }
}

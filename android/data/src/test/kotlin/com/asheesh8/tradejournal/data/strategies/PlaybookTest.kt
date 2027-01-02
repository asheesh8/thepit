package com.asheesh8.tradejournal.data.strategies

import com.asheesh8.tradejournal.data.sync.SyncedItems
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Own
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Score
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.newId
import com.asheesh8.tradejournal.rules.plainText
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.promised
import com.asheesh8.tradejournal.rules.read
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.rules.waitingFor
import java.nio.file.Files
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.JsonPrimitive

class PlaybookTest {
    private val sweep =
        Strategy(
            name = "London sweep",
            words =
                mapOf(
                    StrategyLine.Setup to "a sweep of London low",
                    StrategyLine.Entry to "the 5-minute closes back inside",
                ),
        )

    private fun makePlaybook() =
        Playbook(null).apply {
            put(sweep)
            setDesk(sweep.id, Playbook.Desk("MNQ", risk = 50))
        }

    @Test
    fun testsAddUpInR() {
        val playbook = makePlaybook()
        for (multiple in listOf(1.0, -1.0, 3.0, 0.0)) playbook.logTest(sweep.id, multiple)
        playbook.logTestInDollars(sweep.id, -25.0)
        val score = Score.ofTests(playbook.listTests(sweep.id))
        assertEquals(listOf(5, 2, 2), listOf(score.all, score.won, score.lost))
        assertEquals("up 2.5R", score.net)
        assertEquals("+2.5R", score.sum)
        assertEquals(listOf("−0.5R", "0R", "+3R", "−1R", "+1R"), playbook.listTests(sweep.id).map { it.short })
        assertTrue(playbook.listFreshTests(newId()).isEmpty())
    }

    /** One from the website without a risk turns the total into dollars, never a mix. */
    @Test
    fun dollarsWhenSomeRiskIsUnknown() {
        val tests = listOf(TestTrade(result = 100.0, risk = 50.0), TestTrade(result = -180.0))
        assertEquals("down $80", Score.ofTests(tests).net)
        assertEquals("−$80", Score.ofTests(tests).sum)
        assertEquals("−$180", tests[1].short)
        assertEquals("even", Score.ofTests(emptyList()).net)
        assertEquals("0R", Score.ofTests(listOf(TestTrade(result = 0.0, risk = 50.0))).sum)
        assertEquals("no result", TestTrade().short)
    }

    @Test
    fun removingAStrategyTakesItsTestsAndLeavesTheRest() {
        val playbook = makePlaybook()
        val other = Strategy(name = "Gap")
        playbook.put(other)
        playbook.logTest(sweep.id, 1.0)
        playbook.setDesk(other.id, Playbook.Desk("ES", risk = 10))
        playbook.logTest(other.id, 1.0)
        playbook.put(WriteUp(strategy = sweep.id, title = "1 test", body = "x"))
        playbook.removeStrategy(sweep.id)
        assertEquals(listOf("Gap"), playbook.book.strategies.map { it.name })
        assertEquals(1, playbook.book.tests.size)
        assertTrue(playbook.book.writeUps.isEmpty())
    }

    @Test
    fun aCopyIsPrivateAndHasItsOwnName() {
        val words = mapOf(StrategyLine.Risk to "one micro")
        val other = Strategy(name = "London sweep", words = words, shared = true)
        val copy = makePlaybook().copyIntoMine(other)
        assertEquals("London sweep 2", copy.name)
        assertFalse(copy.shared)
        assertEquals(other.id, copy.copiedFrom)
        assertNotEquals(other.id, copy.id)
        assertEquals(words, copy.words)
    }

    @Test
    fun aWriteUpCountsOnlyNewTests() {
        val playbook = makePlaybook()
        repeat(2) { playbook.logTest(sweep.id, 1.0) }
        playbook.put(WriteUp(strategy = sweep.id, body = "x", at = Clock.now.plusSeconds(1)))
        assertEquals(2, playbook.listFreshTests(sweep.id).size)
        val later = TestTrade(strategy = sweep.id, at = Clock.now.plusSeconds(2), result = 1.0)
        playbook.change { it.copy(tests = it.tests + later) }
        assertEquals(1, playbook.listFreshTests(sweep.id).size)
    }

    @Test
    fun itIsStillThereAfterClosingTheApp() {
        val file = Files.createTempDirectory("playbook").resolve("playbook.json").toFile()
        val playbook = Playbook(file)
        playbook.put(sweep)
        playbook.setDesk(sweep.id, Playbook.Desk("MNQ", risk = 50))
        playbook.logTest(sweep.id, 2.0)
        assertEquals(playbook.book, Playbook(file).book)
        playbook.erase()
        assertTrue(Playbook(file).book.strategies.isEmpty())
    }

    @Test
    fun onlyTheTradersOwnChangesAreSent() {
        val playbook = makePlaybook()
        var sent = 0
        playbook.written = { sent++ }
        playbook.setDesk(sweep.id, Playbook.Desk("ES", risk = 10))
        assertEquals(0, sent)
        playbook.logTest(sweep.id, 1.0)
        assertEquals(1, sent)
    }

    // The two sides

    @Test
    fun settling() {
        fun row(a: String, b: String): Cells = mapOf("a" to JsonPrimitive(a), "b" to JsonPrimitive(b))
        val base = row("1", "1")
        // Each side changed a different line, so both stay.
        assertEquals(row("2", "3"), settleRow(base, row("2", "1"), row("1", "3")))
        assertEquals(row("2", "1"), settleRow(base, row("2", "1"), row("3", "1")))
        assertNull(settleRow(base, null, base))
        assertNull(settleRow(base, base, null))
        // Written beats deleted.
        assertEquals(row("1", "3"), settleRow(base, null, row("1", "3")))
        assertEquals(row("5", "2"), settleRow(null, row("", "2"), row("5", "6")))
    }

    // In the check-in

    private fun answerTheMorning() =
        CheckIn(TradingDay.at(), Sleep.SevenPlus, Mood.Calm, Push.Nothing, Argument.No, body = Body.Fine)

    @Test
    fun waitingForAStrategy() {
        val checkIn = answerTheMorning().answer(Own(sweep.id, "London sweep"))
        assertEquals(Step.Room, checkIn.nextStep)
        assertTrue(checkIn.plainText.endsWith("I’m waiting for London sweep."), checkIn.plainText)
        assertEquals("London sweep", checkIn.waitingFor)
        assertEquals("I’m waiting for London sweep.", checkIn.plan.spoken)
        // The strategy says for itself when to get in.
        assertEquals(listOf("Wait for" to "London sweep"), checkIn.promised)
        val changed = checkIn.answer(Setup.Sweep)
        assertNull(changed.own)
        assertEquals(Step.Level, changed.nextStep)
    }

    @Test
    fun theLastOneUsedComesFirst() {
        val playbook = makePlaybook()
        val older = Strategy(name = "Older", at = Clock.now.minusSeconds(9000))
        playbook.put(older)
        assertEquals(listOf("London sweep", "Older"), playbook.listByLastUse(emptyList()).map { it.name })
        val signedAt = Clock.now.plusSeconds(60)
        val checkIn = answerTheMorning().answer(Own(older.id, older.name)).copy(signedAt = signedAt)
        assertEquals(listOf("Older", "London sweep"), playbook.listByLastUse(listOf(checkIn)).map { it.name })
    }

    // Reading

    @Test
    fun wordsFromTheWebsiteKeepTheirOwnSentences() {
        fun read(strategy: Strategy) = strategy.read(StrategyLine.Setup).map { it.spoken }
        assertEquals(listOf("I wait for a sweep of London low."), read(sweep))
        val fromWebsite = sweep.write(StrategyLine.Setup, "Price sweeps the low.\nAsia range is small")
        assertEquals(listOf("I wait for: Price sweeps the low.", "Asia range is small."), read(fromWebsite))
        val empty = sweep.write(StrategyLine.Setup, "  ")
        assertTrue(read(empty).isEmpty())
        assertEquals(listOf(StrategyLine.Entry), empty.written)
    }

    @Test
    fun aStrategyForOneMarketShowsThatMarket() {
        val strategy = Strategy(name = "Sweep")
        assertNull(strategy.findOnlyMarket(emptyList()))
        assertEquals("MNQ", strategy.findOnlyMarket(listOf("MNQ", "NQ")))
        assertNull(strategy.findOnlyMarket(listOf("MNQ", "MES")))
        assertNull(strategy.findOnlyMarket(listOf("ZB", "MNQ")))
        val forGold = strategy.write(StrategyLine.Market, "MGC only, never at lunch")
        assertEquals("MGC", forGold.findOnlyMarket(listOf("MNQ")))
        assertNull(strategy.write(StrategyLine.Market, "NQ, ES").findOnlyMarket(listOf("NQ")))
    }

    // What the two apps write for each other

    @Test
    fun aTradeIsWrittenInTheSameLettersAsOnTheIPhone() {
        val details = TradeDetails(entry = 21_450.25, exit = 21_431.0, risk = 100)
        val trade = Trade(at = Instant.EPOCH, strategy = "0A0B0C0D-0000-4000-8000-000000000009", details = details)
        val text = SyncedItems.text(Trade.serializer(), trade)
        assertTrue("\"details\":{\"entry\":21450.25,\"exit\":21431,\"risk\":100}" in text, text)
        assertTrue("\"strategy\":\"0A0B0C0D-0000-4000-8000-000000000009\"" in text, text)
        assertEquals(trade, SyncedItems.read(Trade.serializer(), text))
    }

    @Test
    fun entriesFromBeforeThisStillOpen() {
        val trade = Trade(result = 5)
        val text = SyncedItems.text(Trade.serializer(), trade)
        assertFalse("strategy" in text || "details" in text)
        assertEquals(trade, SyncedItems.read(Trade.serializer(), text))
        val checkIn = answerTheMorning().answer(Setup.FourHourGap)
        assertFalse("own" in SyncedItems.text(CheckIn.serializer(), checkIn))
    }
}

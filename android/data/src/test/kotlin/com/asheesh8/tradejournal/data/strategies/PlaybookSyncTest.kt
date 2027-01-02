package com.asheesh8.tradejournal.data.strategies

import com.asheesh8.tradejournal.data.sync.LocalServer
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.WriteUp
import java.io.File
import java.util.UUID
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Strategies and tests against a real database, on this machine only. */
class PlaybookSyncTest : LocalServer() {
    /** A phone with strategies on it. */
    private inner class Desk {
        val phone = Phone()
        lateinit var playbook: Playbook

        init {
            openPlaybook()
        }

        private fun openPlaybook() {
            playbook = Playbook(File(phone.folder, "playbook.json"))
            phone.sync.parts = listOf(PlaybookSync(playbook))
        }

        fun reopen() {
            phone.reopen()
            openPlaybook()
        }

        /** As if a while had passed, so it asks the server even with nothing new here. */
        suspend fun settle() {
            phone.sync.parts = listOf(PlaybookSync(playbook))
            phone.settle()
        }

        /** One strategy with two tests and a write-up. */
        fun fill(): Strategy {
            val words = mapOf(StrategyLine.Setup to "a sweep of London low", StrategyLine.Risk to "$100")
            val strategy = Strategy(name = "London sweep", words = words)
            playbook.put(strategy)
            playbook.setDesk(strategy.id, Playbook.Desk("MNQ", Side.Short, 100))
            playbook.logTest(strategy.id, 2.0)
            playbook.logTest(strategy.id, -1.0)
            playbook.put(
                WriteUp(strategy = strategy.id, title = "2 tests", body = "it works", tests = 2, next = "20 more")
            )
            return strategy
        }
    }

    private fun JsonObject.says(column: String) = getValue(column).jsonPrimitive.content

    private fun Person.mine(table: String, more: String = "") = rows("$table?select=*&user_id=eq.$id$more")

    private fun Person.write(table: String, id: String, change: String) =
        send("rest/v1/$table?id=eq.${id.lowercase()}", change, "PATCH")

    private fun assertFine(vararg desks: Desk) = desks.forEach { assertNull(it.phone.sync.trouble) }

    @Test
    fun itShowsOnTheWebsiteAndOnANewPhone() = test {
        val trader = person()
        val old = Desk()
        val new = Desk()
        val strategy = old.fill()
        old.phone.signIn(trader)
        assertFine(old)
        val row = trader.mine("strategies").single()
        assertEquals("a sweep of London low", row.says("setup_conditions"))
        assertEquals("false", row.says("is_public"))
        val tests = trader.mine("entries", "&order=pnl")
        assertEquals(listOf("-100", "200"), tests.map { it.says("pnl") })
        assertEquals(listOf("backtest", "short"), listOf("trade_context", "direction").map { tests[0].says(it) })
        assertEquals(strategy.id.lowercase(), tests[0].says("strategy_id"))
        assertEquals("20 more", trader.mine("backtest_reflections").single().says("next_follow_through"))
        assertTrue(trader.rows("strategies?select=id&user_id=eq.${trader.id}", visitor = true).isEmpty())
        // None of it counts as a trade on the phone.
        assertTrue(old.phone.trades.isEmpty())

        new.phone.signIn(trader)
        val arrived = new.playbook.book.strategies.single()
        assertEquals(strategy.words, arrived.words)
        assertEquals(listOf(-1.0, 2.0), new.playbook.listTests(strategy.id).mapNotNull { it.multiple }.sorted())
        assertEquals("it works", new.playbook.listWriteUps(strategy.id).single().body)
        assertTrue(abs(arrived.at.toEpochMilli() - strategy.at.toEpochMilli()) < 10)
        // Nothing left to say, and nothing asked.
        val calls = new.phone.calls
        new.phone.settle()
        assertEquals(calls + 1, new.phone.calls)
    }

    @Test
    fun whatIsAlreadyOnTheWebsiteComesDown() = test {
        val trader = person()
        val desk = Desk()
        val id = UUID.randomUUID().toString()
        val strategy = """{"id":"$id","user_id":"${trader.id}","name":"Web one","setup_conditions":"One\nTwo"}"""
        trader.send("rest/v1/strategies", strategy)
        fun entry(symbol: String, pnl: String, context: String) =
            """{"user_id":"${trader.id}","symbol":"$symbol","pnl":$pnl,"trade_context":"$context",""" +
                """"strategy_id":"$id","mindset_rating":7}"""
        trader.send("rest/v1/entries", "[${entry("NQ", "12.5", "backtest")},${entry("ES", "5", "funded")}]")
        desk.phone.signIn(trader)
        assertEquals("One\nTwo", desk.playbook.book.strategies.single().words[StrategyLine.Setup])
        val test = desk.playbook.book.tests.single()
        assertEquals(12.5, test.result)
        assertNull(test.multiple)
        // What the phone doesn't know about is left alone.
        desk.playbook.writeTestNote(test.id, "ok")
        desk.settle()
        val row = trader.mine("entries", "&trade_context=eq.backtest").single()
        assertEquals(listOf("7", "ok"), listOf(row.says("mindset_rating"), row.says("reflection")))
    }

    @Test
    fun bothSidesChangeDifferentLines() = test {
        val trader = person()
        val desk = Desk()
        val id = desk.fill().id
        desk.phone.signIn(trader)
        trader.write("strategies", id, """{"entry_rules":"from the web","is_public":true}""")
        desk.playbook.edit(id) { it.write(StrategyLine.Stop, "from the phone") }
        desk.settle()
        val here = desk.playbook.book.strategies.single()
        assertEquals("from the web", here.words[StrategyLine.Entry])
        assertTrue(here.shared)
        val there = trader.mine("strategies").single()
        val lines = listOf("stop_rules", "entry_rules", "is_public").map { there.says(it) }
        assertEquals(listOf("from the phone", "from the web", "true"), lines)
    }

    @Test
    fun deletingOnEitherSide() = test {
        val trader = person()
        val one = Desk()
        val two = Desk()
        val id = one.fill().id
        one.phone.signIn(trader)
        two.phone.signIn(trader)
        trader.send("rest/v1/entries?id=eq.${one.playbook.book.tests[0].id.lowercase()}", null, "DELETE")
        one.settle()
        assertEquals(1, one.playbook.book.tests.size)
        // A write-up rewritten on one phone while its strategy goes on the other can't come back without it.
        two.playbook.put(two.playbook.book.writeUps.single().copy(body = "new"))
        one.playbook.removeStrategy(id)
        one.settle()
        two.settle()
        one.settle()
        for (desk in listOf(one, two)) {
            val book = desk.playbook.book
            assertTrue(book.strategies.isEmpty() && book.writeUps.isEmpty() && book.tests.isEmpty())
        }
        assertFine(one, two)
        assertTrue(trader.mine("strategies").isEmpty())
    }

    @Test
    fun workWithoutAConnectionAndAPhoneThatForgets() = test {
        val trader = person()
        val desk = Desk()
        val id = desk.fill().id
        desk.phone.signIn(trader)
        desk.phone.down = true
        desk.playbook.logTest(id, 3.0)
        desk.settle()
        assertEquals(Sync.Trouble.Offline, desk.phone.sync.trouble)
        desk.reopen()
        desk.phone.down = false
        desk.settle()
        assertEquals(3, trader.mine("entries").size)
        // A file that can't be read deletes nothing.
        File(desk.phone.folder, "playbook.json").writeText("not a book")
        desk.reopen()
        assertTrue(desk.playbook.book.strategies.isEmpty())
        desk.settle()
        assertEquals(listOf(1, 3), desk.playbook.book.let { listOf(it.strategies.size, it.tests.size) })
    }

    @Test
    fun aTradeCarriesItsStrategy() = test {
        val trader = person()
        val desk = Desk()
        val id = desk.fill().id
        desk.phone.signIn(trader)
        val trade = Trade(result = 40, side = Side.Long, market = "MNQ", strategy = id)
        desk.phone.ledger.add(trade, null)
        desk.settle()
        fun linked() = trader.mine("entries", "&id=eq.${trade.id.lowercase()}").single().says("strategy_id")
        assertEquals(id.lowercase(), linked())
        desk.phone.ledger.linkTrade(trade.id, null)
        desk.settle()
        assertEquals("null", linked())
        // A real trade never comes back as a test.
        assertEquals(2, desk.playbook.book.tests.size)
    }

    @Test
    fun sharingAndCopying() = test {
        val trader = person()
        val other = person()
        val desk = Desk()
        val reader = Desk()
        val id = desk.fill().id
        desk.phone.signIn(trader)
        reader.phone.signIn(other)
        suspend fun found(id: String? = null) = reader.phone.sync.findSharedStrategies(id).orEmpty()
        assertTrue(found(id).isEmpty())
        desk.playbook.edit(id) { it.copy(shared = true) }
        desk.settle()
        assertTrue(found().any { it.strategy.id == id && it.owner == trader.id })
        suspend fun foundOnTheirPage() = reader.phone.sync.findStrategiesSharedBy(trader.id)?.map { it.strategy.id }
        assertEquals(listOf(id), foundOnTheirPage())
        val shared = found(id).single().strategy
        val copy = reader.playbook.copyIntoMine(shared)
        reader.settle()
        val row = other.mine("strategies").single()
        val columns = listOf("source_strategy_id", "is_public", "name").map { row.says(it) }
        assertEquals(listOf(id.lowercase(), "false", copy.name), columns)
        // Copied, and the first one deleted before this phone had a connection.
        val late = reader.playbook.copyIntoMine(shared)
        desk.playbook.removeStrategy(id)
        desk.settle()
        reader.settle()
        assertFine(reader)
        assertEquals(1, other.rows("strategies?select=id&id=eq.${late.id.lowercase()}").size)
        // Write-ups of a shared strategy stay private.
        assertTrue(other.rows("backtest_reflections?select=id").isEmpty())
    }

    @Test
    fun deletingEverythingLeavesWhatWasWrittenOnTheWebsite() = test {
        val trader = person()
        val desk = Desk()
        trader.send("rest/v1/strategies", """{"user_id":"${trader.id}","name":"Web one"}""")
        desk.fill()
        desk.phone.signIn(trader)
        assertTrue(desk.phone.sync.erase())
        assertEquals(listOf("Web one"), trader.mine("strategies").map { it.says("name") })
        assertTrue(trader.mine("entries").isEmpty())
        assertEquals(Playbook.Book(), desk.playbook.book)
    }

    /** More than the server gives in one answer. */
    @Test
    fun thousandsOfTests() = test {
        val trader = person()
        val one = Desk()
        val two = Desk()
        val id = one.fill().id
        val many = List(2300) { TestTrade(strategy = id, market = "MNQ", result = it.toDouble(), risk = 100.0) }
        one.playbook.change { it.copy(tests = it.tests + many) }
        one.phone.signIn(trader)
        two.phone.signIn(trader)
        assertFine(one, two)
        assertEquals(2302, two.playbook.listTests(id).size)
        one.playbook.removeStrategy(id)
        one.settle()
        assertTrue(trader.rows("entries?select=id&user_id=eq.${trader.id}").isEmpty())
    }
}

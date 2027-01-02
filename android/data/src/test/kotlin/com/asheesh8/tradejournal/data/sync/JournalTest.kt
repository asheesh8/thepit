package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.jsonObject

/** The iPhone app and this one read each other's journal, so the form has to stay the same. */
class JournalTest {
    private val day = TradingDay(2027, 1, 1, 6)
    private val at = Instant.parse("2027-01-01T15:07:00.123Z")

    private fun row(kind: String, key: String, body: String) =
        SyncedItems.Row(json.parseToJsonElement("""{"kind":"$kind","key":"$key","rev":3,"body":$body}""").jsonObject)

    /**
     * Every line in the file was written by the iPhone app's own code. This app has to read each one and write the same
     * letters.
     */
    @Test
    fun theSameLettersAsTheIPhone() {
        val lines = javaClass.getResource("/iphone-journal.txt")!!.readText().trim().lines()
        val pieces = lines.associate {
            it.split(" ", limit = 2).let { (key, text) ->
                SyncedItems.Key(SyncedItems.Kind.of(key.substringBefore("/")), key.substringAfter("/")) to text
            }
        }
        for ((key, text) in pieces) assertEquals(text, row(key.kind.key, key.key, text).body)
        // And the long way: into the book, and out again.
        val ledger = Ledger(null)
        val store = CheckInStore(null)
        ledger.apply(pieces)
        store.apply(pieces)
        assertEquals(pieces, SyncedItems(store.signed, ledger.book).items)
        assertEquals(SyncedItems.Kind.entries.toSet(), pieces.keys.map { it.kind }.toSet())
    }

    @Test
    fun theOrderOfTheServersWordsDoesNotMatter() {
        val mixed =
            row(
                "week",
                "2026-12-28",
                """{"week":{"year":2026,"month":12,"day":28,"weekday":2},"change":"two trades","somethingNew":1}""",
            )
        assertEquals("""{"change":"two trades","week":{"day":28,"month":12,"weekday":2,"year":2026}}""", mixed.body)
    }

    @Test
    fun whatCannotBeReadIsNotDeleted() {
        val new = row("trade", "x", """{"side":"sideways"}""")
        assertTrue(new.unreadable && new.body == null)
        val gone = row("trade", "x", "null")
        assertTrue(!gone.unreadable && gone.body == null)
    }

    @Test
    fun settling() {
        fun account(balance: Int) =
            SyncedItems.text(
                PropAccount.serializer(),
                PropAccount.new("A", 50_000, 2_000, LimitRule.Fixed, balance = balance, now = at).copy(id = "A"),
            )
        assertEquals(
            account(49_000),
            SyncedItems.settle(SyncedItems.Kind.Account, account(49_000), account(49_500), day),
        )
        assertEquals(
            account(49_000),
            SyncedItems.settle(SyncedItems.Kind.Account, account(49_500), account(49_000), day),
        )
        fun checkIn(seconds: Long) =
            SyncedItems.text(CheckIn.serializer(), CheckIn(day, signedAt = at.plusSeconds(seconds)))
        assertEquals(checkIn(0), SyncedItems.settle(SyncedItems.Kind.CheckIn, checkIn(60), checkIn(0), day))
        assertEquals("x", SyncedItems.settle(SyncedItems.Kind.Week, "x", null, day))
        assertEquals("x", SyncedItems.settle(SyncedItems.Kind.Week, null, "x", day))
        assertNull(SyncedItems.settle(SyncedItems.Kind.Week, null, null, day))
    }

    @Test
    fun piecesGoBackIntoTheBook() {
        val one = Trade(at = at, day = day, result = 1)
        val two = Trade(at = at.plusSeconds(60), day = day, result = 2)
        val three = Trade(at = at.minusSeconds(60), day = day, result = 3)
        val ledger = Ledger(null)
        ledger.change { it.copy(trades = listOf(one, two)) }
        fun key(trade: Trade) = SyncedItems.Key(SyncedItems.Kind.Trade, trade.id.lowercase())
        ledger.apply(
            mapOf(
                key(one) to null,
                key(two) to SyncedItems.text(Trade.serializer(), two.copy(result = 5)),
                key(three) to SyncedItems.text(Trade.serializer(), three),
            )
        )
        assertEquals(listOf(3, 5), ledger.book.trades.map { it.result })
        ledger.apply(
            mapOf(SyncedItems.today to """{"doneDay":{"day":1,"month":1,"weekday":6,"year":2027},"doneCount":2}""")
        )
        assertEquals(day, ledger.book.doneDay)
        ledger.apply(mapOf(SyncedItems.today to null))
        assertNull(ledger.book.doneDay)
    }

    @Test fun usernames() = assertEquals("bigloss_99andmo", Sync.username(" Big Loss_é-99 and more "))
}

package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import java.io.File
import java.time.Instant
import kotlin.io.path.createTempDirectory
import kotlin.test.*

/** The journal is kept in a file, and never written over when it can't be read. */
class LedgerTest {
    private val monday = Instant.parse("2027-01-04T15:00:00Z")
    private val today = TradingDay.at(monday)

    private fun account(rule: LimitRule, lock: Int? = null, balance: Int = 50_000, highest: Int? = null) =
        PropAccount.new("A", 50_000, 2_000, rule, lock, balance = balance, highest = highest, now = monday)

    @Test
    fun savesReadsBackAndNeverWritesOverWhatItCannotRead() {
        val file = File(createTempDirectory().toFile(), "ledger.json")
        val first = Ledger(file)
        first.change {
            it.copy(accounts = listOf(account(LimitRule.Fixed)), trades = listOf(Trade(result = -5, market = "MNQ")))
        }
        assertFalse(first.saveFailed)
        assertEquals(first.book, Ledger(file).book)
        assertTrue(first.keepChart(byteArrayOf(1, 2), first.book.trades[0].id))

        file.writeText("not a ledger")
        val second = Ledger(file)
        second.change { it.copy(doneDay = today) }
        assertEquals(1, file.parentFile.list()!!.count { "unread" in it })

        second.erase()
        assertTrue(file.parentFile.list()!!.isEmpty())
    }

    /** Times and days that are "now" when they are written have to be the same when they are read days later. */
    @Test
    fun whatWasWrittenTodayIsStillThatDayNextWeek() {
        val file = File(createTempDirectory().toFile(), "ledger.json")
        val ledger = Ledger(file)
        repeat(20) {
            ledger.change { book ->
                book.copy(trades = book.trades + Trade(), money = book.money + Money(kind = MoneyKind.Fee, amount = 1))
            }
        }
        val before = Clock.shiftMillis
        try {
            Clock.shiftMillis += 7 * 86_400_000L
            assertEquals(ledger.book, Ledger(file).book)
        } finally {
            Clock.shiftMillis = before
        }
    }

    @Test
    fun aFailedSaveSaysSo() {
        val ledger = Ledger(File("/dev/null/ledger.json"))
        ledger.change { it.copy(doneDay = today) }
        assertTrue(ledger.saveFailed)
        assertNotNull(ledger.book.doneDay)
    }
}

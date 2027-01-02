package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.tradesWithoutTheirAccount
import java.nio.file.Files
import java.time.Duration
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Trades outlive their account, and can be given to another. */
class TradeAccountsTest {
    private val morning = Instant.ofEpochSecond(1_798_815_600)
    private val old = PropAccount.new("Old", 50_000, 2_000, LimitRule.Fixed, now = morning)
    private val new = PropAccount.new("New", 50_000, 2_000, LimitRule.HighestClose, now = morning)
    private val ledger = Ledger(null).apply { change { it.copy(accounts = listOf(old, new)) } }

    private fun log(result: Int, account: String?): Trade {
        val at = morning.plusSeconds(600)
        val trade = Trade(at = at, day = TradingDay.at(at), result = result, account = account)
        ledger.add(trade, promise = null, now = at)
        return trade
    }

    private fun balances() = ledger.book.accounts.map { it.balance }

    private fun daysLater(days: Long) = TradingDay.at(morning.plus(Duration.ofDays(days)))

    @Test
    fun movingATradeMovesItsDollars() {
        val loss = log(-100, old.id)
        ledger.moveTrades(listOf(loss), new.id)
        assertEquals(listOf(50_000, 49_900), balances())
        assertEquals(new.id, ledger.book.trades.single().account)

        ledger.moveTrades(listOf(loss), new.id)
        assertEquals(listOf(50_000, 49_900), balances(), "It was there already")

        ledger.moveTrades(listOf(loss), null)
        assertEquals(listOf(50_000, 50_000), balances())
    }

    @Test
    fun aBalanceTypedAfterTheTradeAlreadyHasIt() {
        val loss = log(-100, old.id)
        ledger.removeAccount(old.id)
        val later =
            PropAccount.new(
                "Later",
                150_000,
                4_500,
                LimitRule.Fixed,
                now = morning.plusSeconds(3_600),
            )
        ledger.change { it.copy(accounts = it.accounts + later) }
        assertEquals(listOf(loss.id), ledger.book.tradesWithoutTheirAccount.map { it.id })

        ledger.moveTrades(ledger.book.tradesWithoutTheirAccount, later.id)

        assertEquals(150_000, ledger.account(later.id)?.balance)
        assertTrue(ledger.book.tradesWithoutTheirAccount.isEmpty())
    }

    @Test
    fun aTradeOnNoAccountIsLeftAlone() {
        log(-100, null)
        assertTrue(ledger.book.tradesWithoutTheirAccount.isEmpty())
    }

    @Test
    fun anEarlierWinRaisesALimitThatFollowsTheClose() {
        val win = log(500, old.id)
        ledger.open(daysLater(4))
        ledger.moveTrades(listOf(win), new.id)
        assertEquals(48_500, ledger.account(new.id)?.limit)
    }

    @Test
    fun aRemovedAccountComesBackWithItsTradesAndDollars() {
        val file = Files.createTempDirectory("ledger").resolve("ledger.json").toFile()
        val saved = Ledger(file)
        val account = PropAccount.told("Apex 50K", 1_250, Clock.now)
        saved.change { it.copy(accounts = listOf(account)) }
        saved.add(Trade(result = -50, account = account.id), promise = null)
        saved.removeAccount(account.id)
        assertEquals(1, saved.book.trades.size)

        // Also after closing the app.
        val reopened = Ledger(file)
        reopened.open()
        reopened.bringBackAccount()

        assertEquals(listOf(account.id), reopened.book.accounts.map { it.id })
        assertEquals(1_200, reopened.book.accounts.single().room(TradingDay.at()))
        assertNull(reopened.returnableAccount)
    }

    @Test
    fun aRemovedAccountIsForgottenNextSession() {
        ledger.removeAccount(old.id)
        ledger.open(daysLater(4))
        assertNull(ledger.book.removedAccount)
    }

    @Test
    fun anAccountWithTheSameNameIsNotDoubled() {
        ledger.removeAccount(old.id)
        ledger.change { it.copy(accounts = listOf(new.copy(name = "Old"))) }
        ledger.bringBackAccount()
        assertEquals(1, ledger.book.accounts.size)
    }
}

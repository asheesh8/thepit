package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.data.strategies.Playbook
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.WriteUp
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Screens change saved data only through a named action. Each one is checked here, without a screen. */
class StoreActionsTest {
    private val today = TradingDay.at()
    private val ledger = Ledger(null)

    private fun account(name: String) = PropAccount.new(name, 50_000, 2_000, LimitRule.Fixed, balance = 50_000)

    // The walk and the week

    @Test
    fun endingTheWalkTakesItAway() {
        val walk = Hold(today, Promise.WalkAway, HoldReason.TwoLosses, signed = true, until = Instant.MAX)
        ledger.change { it.copy(hold = walk) }
        ledger.endHold()
        assertNull(ledger.book.hold)
    }

    @Test
    fun aWeekHasOneNote() {
        val lastWeek = WeekNote(today.previous, change = "Wait for the close")
        ledger.keep(lastWeek)
        ledger.keep(WeekNote(today, change = "Trade less"))
        ledger.keep(WeekNote(today, change = "Stop at noon"))
        assertEquals(listOf(lastWeek, WeekNote(today, change = "Stop at noon")), ledger.book.weeks)
    }

    // Trades

    @Test
    fun linkingATradeLeavesTheOthersAlone() {
        val first = Trade(result = 100)
        val second = Trade(result = -50)
        ledger.change { it.copy(trades = listOf(first, second)) }

        ledger.linkTrade(first.id, "sweep")
        assertEquals(listOf("sweep", null), ledger.book.trades.map { it.strategy })

        ledger.linkTrade(first.id, null)
        assertEquals(listOf(null, null), ledger.book.trades.map { it.strategy })
    }

    @Test
    fun aNoteLosesTheSpaceAroundIt() {
        val trade = Trade(result = 100)
        ledger.change { it.copy(trades = listOf(trade)) }
        ledger.writeNote(trade.id, " Waited for it\n")
        assertEquals("Waited for it", ledger.book.trades.single().note)
    }

    // Accounts

    @Test
    fun aSecondAccountWithTheSameNameGetsANumber() {
        assertEquals("Apex 50K", ledger.freeName("Apex 50K"))
        ledger.add(account("Apex 50K"))
        assertEquals("Apex 50K #2", ledger.freeName("Apex 50K"))
        ledger.add(account("Apex 50K #2"))
        assertEquals("Apex 50K #3", ledger.freeName("Apex 50K"))
    }

    /** The check-in said this account had $50,000 this morning, so $300 less now was lost today. */
    @Test
    fun aDropSinceTheCheckInWasLostToday() {
        val apex = account("Apex 50K")
        ledger.add(apex)
        val checkIn = CheckIn(today, account = Account("Apex 50K", 2_000), signedAt = Clock.now)

        ledger.typeBalance(apex.id, 49_700, closed = false, checkIn)
        assertEquals(49_700, ledger.account(apex.id)?.balance)
        assertEquals(-300, ledger.account(apex.id)?.unlogged)
    }

    /** Another account was named this morning, but a trade today says what this one had too. */
    @Test
    fun aDropOnAnAccountTradedTodayWasLostToday() {
        val apex = account("Apex 50K")
        ledger.add(apex)
        ledger.add(Trade(result = -100, account = apex.id), promise = Promise.WalkAway)
        val checkIn = CheckIn(today, account = Account("Topstep 50K", 2_000), signedAt = Clock.now)

        ledger.typeBalance(apex.id, 49_700, closed = false, checkIn)
        assertEquals(-200, ledger.account(apex.id)?.unlogged)
    }

    /** A trade can be logged before the check-in. Without a signature the day has no number to count a drop from. */
    @Test
    fun aDropBeforeSigningIsNotTodaysEvenAfterATrade() {
        val apex = account("Apex 50K")
        ledger.add(apex)
        ledger.add(Trade(result = -100, account = apex.id), promise = Promise.WalkAway)
        val before = ledger.account(apex.id)?.unlogged
        ledger.typeBalance(apex.id, 49_700, closed = false, CheckIn(today))
        assertEquals(before, ledger.account(apex.id)?.unlogged)
    }

    /** Nothing said what it had this morning, so the old balance may be from last week. */
    @Test
    fun aDropWithNothingToCompareToIsNotTodays() {
        val apex = account("Apex 50K")
        ledger.add(apex)
        ledger.typeBalance(apex.id, 49_700, closed = false, CheckIn(today))
        assertEquals(49_700, ledger.account(apex.id)?.balance)
        assertNull(ledger.account(apex.id)?.unlogged)
    }

    // Write-ups

    @Test
    fun aWriteUpKeepsItsWordsWhenItIsDoneOrShared() {
        val playbook = Playbook(null)
        val writeUp =
            WriteUp(
                strategy = "sweep",
                title = "12 tests",
                body = "It works best after a sweep",
                next = "Test 20 more",
            )
        playbook.put(writeUp)

        playbook.markWriteUp(writeUp.id, isDone = true)
        playbook.shareWriteUp(writeUp.id, isShared = true)

        assertEquals(listOf(writeUp.copy(done = true, shared = true)), playbook.book.writeUps)
    }
}

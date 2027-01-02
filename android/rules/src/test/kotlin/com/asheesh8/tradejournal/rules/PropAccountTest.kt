package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlin.test.*

/** Worked numbers from the firms' own help pages, read January 1, 2027, the same as the iPhone's. */
class PropAccountTest {
    private val monday = Instant.parse("2027-01-04T15:00:00Z")
    private val tuesday = Instant.parse("2027-01-05T15:00:00Z")
    private val today = TradingDay.at(monday)
    private val tomorrow = TradingDay.at(tuesday)

    private fun plan(name: String) = Plan.all.first { it.name == name }

    private fun account(rule: LimitRule, lock: Int? = null, balance: Int = 50_000, highest: Int? = null) =
        PropAccount.new("A", 50_000, 2_000, rule, lock, balance = balance, highest = highest, now = monday)

    /** Topstep's example: $500 up lifts the limit to $48,500, and $500 down leaves it there. */
    @Test
    fun topstepCombineFollowsTheClose() {
        var a = account(LimitRule.HighestClose, 50_000)
        assertEquals(48_000, a.limit)
        a = a.typeBalance(50_500, true, now = monday)
        assertEquals(48_500, a.limit)
        a = a.typeBalance(50_000, true, now = tuesday)
        assertEquals(48_500, a.limit)
        assertEquals(1_500, a.room(tomorrow))
    }

    /** The research example the old Vault gets wrong: closed at $51,500, now $50,200, so $700 is left. */
    @Test
    fun sevenHundredLeft() = assertEquals(700, account(LimitRule.HighestClose, 50_000, 50_200, 51_500).room(today))

    @Test
    fun topstepLocksAtTheStart() {
        val a = account(LimitRule.HighestClose, 50_000).typeBalance(53_000, true, now = monday)
        assertEquals(50_000, a.limit)
        assertTrue(a.isLocked)
        assertEquals(3_000, a.room(today))
    }

    /** Topstep's funded example: starts at $0 with the limit at -$2,000, and locks at $0. A payout puts it at $0. */
    @Test
    fun topstepExpressFunded() {
        var a = plan("50K Express Funded").account(0, null)
        assertEquals(-2_000, a.limit)
        a = a.typeBalance(500, true, now = monday)
        assertEquals(-1_500, a.limit)
        a = a.paidOut(200)
        assertEquals(0, a.limit)
        assertEquals(300, a.balance)
        assertEquals(0, a.typeBalance(2_000, true, now = tuesday).limit)
    }

    /** Apex's end-of-day example, step by step. */
    @Test
    fun apexEndOfDay() {
        var a = plan("50K end of day").account(50_000, null)
        for ((close, limit) in listOf(50_800 to 48_800, 51_600 to 49_600, 50_900 to 49_600, 52_000 to 50_000)) {
            a = a.typeBalance(close, true, now = monday)
            assertEquals(limit, a.limit)
        }
    }

    /** Apex's intraday example: open profit to $50,900 lifts the limit, and giving it back doesn't lower it. */
    @Test
    fun apexIntraday() {
        var a = plan("50K intraday").account(50_000, null).typeHighest(50_900)
        assertEquals(48_900, a.limit)
        a = a.typeBalance(50_300, false, now = monday)
        assertEquals(48_900, a.limit)
    }

    /** Apex funded: the limit stops at the start plus $100. */
    @Test
    fun apexFundedLock() {
        assertEquals(50_100, account(LimitRule.HighestBalance, 50_100, 52_100).limit)
        assertEquals(50_100, account(LimitRule.HighestBalance, 50_100, 54_000).limit)
    }

    @Test
    fun staticNeverMoves() {
        val a = account(LimitRule.Fixed).typeBalance(52_000, true, now = monday)
        assertEquals(48_000, a.limit)
        assertEquals(4_000, a.room(today))
    }

    @Test
    fun middayBalanceDoesNotMoveAClosingLimit() {
        val a = account(LimitRule.HighestClose, 50_000).typeBalance(51_000, false, now = monday)
        assertEquals(48_000, a.limit)
        // Nobody closed the day, so the last balance counts as the close.
        assertEquals(49_000, a.roll(tomorrow).limit)
    }

    @Test
    fun unknownRuleNeverShowsANumber() {
        val a = account(LimitRule.Unknown)
        assertNull(a.limit)
        assertNull(a.room(today))
        assertEquals(1.0, a.used(today))
    }

    @Test
    fun aTypedRoomLastsOneDay() {
        var a = PropAccount.told("B", 1_250, monday)
        assertEquals(1_250, a.room(today))
        a = a.traded(-200)
        assertEquals(1_050, a.room(today))
        assertNull(a.roll(tomorrow).room(tomorrow))
    }

    @Test
    fun touchingTheLimitFails() {
        assertTrue(account(LimitRule.Fixed, balance = 48_000).failed)
        assertFalse(account(LimitRule.Fixed, balance = 48_001).failed)
    }
}

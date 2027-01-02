package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.Why
import com.asheesh8.tradejournal.rules.spoken
import java.time.Instant
import kotlin.test.*

/** What today allows, after each thing a trader can write down. */
class DayStateTest {
    private val monday = Instant.parse("2027-01-04T15:00:00Z")
    private val tuesday = Instant.parse("2027-01-05T15:00:00Z")
    private val today = TradingDay.at(monday)
    private val tomorrow = TradingDay.at(tuesday)

    private fun account(rule: LimitRule, lock: Int? = null, balance: Int = 50_000, highest: Int? = null) =
        PropAccount.new("A", 50_000, 2_000, rule, lock, balance = balance, highest = highest, now = monday)

    private fun signed(promise: Promise = Promise.WalkAway, loss: Int = 300, trades: Int = 4) =
        CheckIn(
            today,
            sleep = Sleep.SevenPlus,
            account = Account("A", 700),
            stop = Stop(loss, trades),
            setup = Setup.FourHourGap,
            promise = promise,
            signedAt = monday,
        )

    private fun Ledger.trade(result: Int, want: Want? = null) =
        Trade(
            at = monday.plusSeconds(60),
            day = today,
            result = result,
            market = "MNQ",
            account = book.accounts.firstOrNull()?.id,
            want = want,
        )

    private fun Ledger.trade(result: Int, c: CheckIn?, want: Want? = null) =
        trade(result, want).also { add(it, c?.promise, monday) }

    private fun ledger(account: PropAccount = account(LimitRule.HighestClose, 50_000, 50_200, 51_500)) =
        Ledger(null).apply { change { it.copy(accounts = listOf(account)) } }

    private fun state(c: CheckIn, l: Ledger) = DayState.of(c, l.book, today)

    private fun stopped(why: Why) = DayState.Page.Stopped(why)

    @Test
    fun oneLossThenThePromise() {
        val l = ledger()
        val c = signed()
        assertEquals(300, state(c, l).left)
        l.trade(-100, c, Want.NextSetup)
        assertEquals(200, state(c, l).left)
        assertEquals(3, state(c, l).tradesLeft)
        assertEquals(DayState.Page.Open, state(c, l).page)
        l.trade(-100, c, Want.NextSetup)
        assertEquals(monday.plusSeconds(900), assertIs<DayState.Page.Holding>(state(c, l).page).hold.until)
        assertEquals(50_000, l.book.accounts[0].balance)
    }

    @Test
    fun wantingTheMoneyBackBringsThePromiseAfterOneLoss() {
        val l = ledger()
        l.trade(-100, signed(), Want.MoneyBack)
        assertEquals(HoldReason.MoneyBack, l.book.hold?.reason)
    }

    @Test
    fun aWinBreaksTheRowAndNeverRaisesTheStop() {
        val l = ledger()
        val c = signed()
        for (result in listOf(-50, 400, -50)) l.trade(result, c)
        assertNull(l.book.hold)
        assertEquals(300, state(c, l).left)
    }

    @Test
    fun stops() {
        val l = ledger()
        val c = signed(loss = 200)
        l.trade(-200, c)
        assertEquals(stopped(Why.Loss), state(c, l).page)
        val m = ledger()
        val d = signed(trades = 1)
        m.trade(50, d)
        assertEquals(stopped(Why.Trades), state(d, m).page)
        val n = ledger()
        val e = signed(Promise.StopForDay)
        repeat(2) { n.trade(-10, e) }
        assertEquals(stopped(Why.Promised), state(e, n).page)
    }

    @Test
    fun tradingAfterSigningNoTradeStops() {
        val l = ledger()
        val c = signed().copy(setup = Setup.None, promise = null, stop = null, account = null)
        assertEquals(DayState.Page.NotTrading, state(c, l).page)
        l.trade(-10, null as CheckIn?)
        assertEquals(stopped(Why.NoTrade), state(c, l).page)
    }

    @Test
    fun theNumberIsNeverMoreThanTheAccountHasOrTheMorningAllowed() {
        val l = ledger(account(LimitRule.Fixed, balance = 48_250))
        val c = signed()
        assertEquals(250, state(c, l).left, "A $300 stop with $250 of room")
        l.trade(200, c)
        assertEquals(300, state(c, l).left, "The win made room in the account, and the signed stop still holds")
    }

    @Test
    fun howLongTheyStayedAway() {
        val l = ledger()
        fun add(result: Int, minute: Long) {
            val at = monday.plusSeconds(minute * 60)
            l.add(l.trade(result).copy(at = at), Promise.WalkAway, at)
        }
        add(-10, 0)
        add(20, 1)
        add(-10, 2)
        add(-10, 5)
        assertNull(l.minutesAway(today))
        add(-10, 11)
        assertEquals(6, l.minutesAway(today))
    }

    @Test
    fun theNearestLimitWins() {
        val small = ledger(account(LimitRule.Fixed, balance = 48_120))
        val c = signed()
        assertEquals(120, state(c, small).left)
        assertEquals(DayState.Nearest.Account, state(c, small).nearest)
        val firm = ledger(account(LimitRule.Fixed).copy(dailyLoss = 250))
        assertEquals(250, state(c, firm).left)
        assertEquals(DayState.Nearest.Daily, state(c, firm).nearest)
    }

    @Test
    fun removingATradePutsTheBalanceBackUnlessItWasTypedSince() {
        val l = ledger()
        val t = l.trade(-100)
        l.add(t, null, monday)
        l.remove(t)
        assertEquals(50_200, l.book.accounts[0].balance)
        l.add(t, null, monday)
        l.update(l.book.accounts[0].id) { it.typeBalance(50_150, true, now = tuesday) }
        l.remove(t)
        assertEquals(50_150, l.book.accounts[0].balance)
    }

    @Test
    fun theCheckInAndAccountsAgree() {
        val l = ledger()
        l.useRoomFromCheckIn(Account("A", 500), monday)
        assertEquals(500, l.book.accounts[0].room(today))
        assertEquals(49_500, l.book.accounts[0].limit)
        l.useRoomFromCheckIn(Account("New", 900), monday)
        assertEquals(listOf("New", "A"), l.rooms(today, "New").map { it.name })
    }

    // A bad day

    @Test
    fun readingTheCheckInAgainDoesNotEraseLosses() {
        val l = ledger()
        val c = signed()
        l.useRoomFromCheckIn(c.account!!, monday)
        l.trade(-250, c)
        l.useRoomFromCheckIn(c.account!!, monday)
        assertEquals(450, l.book.accounts[0].room(today))
        l.useRoomFromCheckIn(Account("A", 400), monday)
        assertEquals(400, l.book.accounts[0].room(today), "A new answer still counts")
    }

    @Test
    fun winningItBackDoesNotReopenTheDay() {
        val l = ledger()
        val c = signed()
        l.trade(-300, c)
        l.trade(250, c)
        assertEquals(stopped(Why.Loss), state(c, l).page)
        assertEquals(0, state(c, l).left)
    }

    @Test
    fun aFailedAccountStaysFailedUntilTheFirmSaysOtherwise() {
        val l = ledger(account(LimitRule.Fixed, balance = 48_100))
        val c = signed()
        l.trade(-100, c)
        l.trade(500, c)
        assertEquals(stopped(Why.Account), state(c, l).page)
        l.update(l.book.accounts[0].id) { it.typeBalance(48_600, false, now = monday) }
        assertFalse(l.book.accounts[0].failed)
        assertTrue(PropAccount.told("B", 50, monday).traded(-50).traded(200).failed)
    }

    @Test
    fun aMistypedLossDoesNotFailTheAccount() {
        val l = ledger(account(LimitRule.Fixed, balance = 48_100))
        val slip = l.trade(-1_000, null as CheckIn?)
        assertTrue(l.book.accounts[0].failed)
        l.remove(slip)
        assertFalse(l.book.accounts[0].failed)
        assertEquals(48_100, l.book.accounts[0].balance)
    }

    @Test
    fun tradingAfterTheCloseOpensTheDayAgain() {
        val l = ledger()
        val c = signed()
        fun close() =
            l.trades(today).let {
                l.close(
                    Closing(
                        today,
                        true,
                        kept = Limits.Kept,
                        note = "stop sooner",
                        stop = c.stop,
                        count = it.size,
                        logged = Closing.broken(it, c.stop),
                    )
                )
            }
        l.trade(-100, c)
        close()
        assertEquals(DayState.Page.Closed, state(c, l).page)
        assertEquals(true, l.closing(today)?.keptLimits)
        val more = l.trade(-50, c)
        assertEquals(stopped(Why.Reopened), state(c, l).page)
        assertEquals("stop sooner", l.noteForToday(tomorrow)?.second)
        l.remove(more)
        assertEquals(DayState.Page.Closed, state(c, l).page, "It was a mistake, so the close stands")
        l.trade(-400, c)
        assertEquals(stopped(Why.Loss), state(c, l).page)
        close()
        assertEquals(false, l.closing(today)?.keptLimits)
        assertEquals("said I kept my limits, but went past my loss.", l.closing(today)?.result?.spoken)
        assertNull(l.book.reopened)
    }

    @Test
    fun whatTheLogSaysAboutTheLimits() {
        val l = ledger()
        val stop = Stop(300, 2)
        fun said(vararg results: Int) = Closing.broken(results.map { l.trade(it) }, stop)
        assertNull(said(-100, -200))
        assertNull(said(-305), "Slippage on the last trade")
        assertEquals(Limits.PastLoss, said(-400))
        assertEquals(Limits.PastLoss, said(-300, 250))
        assertEquals(Limits.TooMany, said(10, 10, 10))
        assertEquals(Limits.TooMany, Closing.broken(listOf(l.trade(50)), Stop(0, 0)))
    }

    @Test
    fun anotherAccountTradedTodayCounts() {
        val l = ledger()
        val c = signed()
        val other = PropAccount.new("B", 50_000, 2_000, LimitRule.Fixed, balance = 48_150, now = monday)
        l.change { it.copy(accounts = it.accounts + other) }
        assertEquals(300, state(c, l).left, "Not traded today, so it says nothing")
        l.add(l.trade(-100).copy(account = other.id), c.promise, monday)
        assertEquals(50, state(c, l).left)
        assertEquals("B", state(c, l).account?.name)
        l.add(l.trade(-50).copy(account = other.id), c.promise, monday)
        assertEquals(stopped(Why.Account), state(c, l).page)
    }

    @Test
    fun stoppingWithoutACheckIn() {
        val l = ledger()
        l.trade(-100, null as CheckIn?)
        l.change { it.copy(doneDay = today) }
        assertEquals(stopped(Why.Chose), state(CheckIn(today), l).page)
    }

    @Test
    fun oneLossNeverBringsTheTwoLossPromise() {
        val l = ledger()
        val c = signed(Promise.StopForDay)
        l.trade(-50, c, Want.MoneyBack)
        assertEquals(Promise.WalkAway, l.book.hold?.promise)
        val slip = l.trade(-50, c, Want.NextSetup)
        assertEquals(stopped(Why.Promised), state(c, l).page)
        l.remove(slip)
        assertNull(l.book.hold)
    }

    @Test
    fun aPromiseThatEndedTheDayIsNotSwappedForAWalk() {
        val l = ledger()
        val c = signed(Promise.StopForDay, trades = 9)
        val first = l.trade(10, c)
        repeat(2) { l.trade(-20, c) }
        l.trade(5, c)
        l.trade(-20, c, Want.MoneyBack)
        assertEquals(stopped(Why.Promised), state(c, l).page)
        l.remove(first)
        assertEquals(stopped(Why.Promised), state(c, l).page, "Removing another trade changes nothing")
    }

    @Test
    fun tradingAfterChoosingToStopSaysSo() {
        val l = ledger()
        val c = signed()
        repeat(2) { l.trade(-20, c) }
        l.stopForToday(today)
        assertEquals(stopped(Why.Chose), state(c, l).page)
        l.trade(-20, c)
        assertEquals(stopped(Why.Again), state(c, l).page)
    }

    @Test
    fun removingAnotherTradeKeepsTheAccountFailed() {
        val l = ledger(account(LimitRule.Fixed, balance = 48_100))
        val win = l.trade(10, null as CheckIn?)
        l.trade(-120, null as CheckIn?)
        l.trade(300, null as CheckIn?)
        l.remove(win)
        assertTrue(l.book.accounts[0].failed)
    }

    @Test
    fun aLossThatWasOnlyTypedStillCounts() {
        val l = ledger()
        val c = signed()
        val id = l.book.accounts[0].id
        fun type(balance: Int, counts: Boolean = true) = l.update(id) { it.typeBalance(balance, false, counts, monday) }
        type(50_150, false)
        assertEquals(300, state(c, l).left, "Before the check-in it says nothing about today")
        l.trade(-100, c)
        type(49_950)
        assertEquals(-100, state(c, l).unlogged)
        assertEquals(100, state(c, l).left)
        type(50_050)
        assertEquals(200, state(c, l).left, "Typed back up, so only the log counts")
        type(49_800)
        assertEquals(stopped(Why.Loss), state(c, l).page)
        l.open(tomorrow)
        assertNull(l.book.accounts[0].unlogged)
    }
}

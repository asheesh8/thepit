package com.asheesh8.tradejournal.rules

import java.io.File
import java.time.Instant
import kotlin.io.path.createTempDirectory
import kotlin.test.*

/**
 * The iPhone app's ledger tests, in Kotlin: worked numbers from the firms' own help pages, read January 1, 2027, plus
 * what the app adds around them.
 */
class LedgerTest {
    private val monday = Instant.parse("2027-01-04T15:00:00Z")
    private val tuesday = Instant.parse("2027-01-05T15:00:00Z")
    private val today = TradingDay.at(monday)
    private val tomorrow = TradingDay.at(tuesday)

    private fun plan(name: String) = Plan.all.first { it.name == name }

    private fun account(rule: LimitRule, lock: Int? = null, balance: Int = 50_000, highest: Int? = null) =
        PropAccount.new("A", 50_000, 2_000, rule, lock, balance = balance, highest = highest, now = monday)

    // The limit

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

    // The day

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

    // Patterns

    private fun history(count: Int, short: Set<Int>, broke: Set<Int>): Pair<List<CheckIn>, List<Closing>> {
        val days = generateSequence(today) { it.previous }.take(count).toList()
        return days
            .mapIndexed { i, day ->
                CheckIn(day, sleep = if (i in short) Sleep.Under5 else Sleep.SevenPlus, signedAt = monday)
            }
            .reversed() to
            days
                .mapIndexed { i, day -> Closing(day, true, kept = if (i in broke) Limits.TooMany else Limits.Kept) }
                .reversed()
    }

    @Test
    fun patternsWaitForTenDaysAndCountBothSides() {
        val few = history(9, setOf(0, 1, 2, 3), setOf(0, 1, 2))
        assertTrue(Pattern.find(few.first, few.second).isEmpty())
        val enough = history(14, setOf(0, 1, 2, 3, 4), setOf(0, 1, 2, 9))
        val found = Pattern.find(enough.first, enough.second).single()
        assertEquals("sleep", found.id)
        assertEquals(listOf(3, 5, 1, 9), listOf(found.broke, found.days, found.otherBroke, found.otherDays))
    }

    @Test
    fun fourShortNightsSayWhatIsMissing() {
        val (checkIns, closings) = history(12, setOf(0, 1, 2, 3), setOf(0, 1, 2, 3))
        assertTrue(Pattern.find(checkIns, closings).isEmpty())
        assertEquals("1 more short night and I can compare sleep.", Pattern.missing(checkIns, closings))
    }

    @Test
    fun streakSkipsWeekends() {
        val (checkIns, closings) = history(7, emptySet(), setOf(0, 1, 2))
        assertEquals(7, Pattern.streak(checkIns, closings, today))
        assertEquals(7, Pattern.streak(checkIns, closings, tomorrow))
    }

    // Keeping it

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

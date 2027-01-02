package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.answer
import java.io.File
import java.time.Duration
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Plays the days in `shared/example-days.json`. The iPhone plays the same file, so both apps stop at the same moment.
 */
class ExampleDaysTest {
    @Serializable private data class ExampleFile(val about: List<String>, val days: List<Day>)

    @Serializable
    private data class Day(
        val name: String,
        val accounts: List<ExampleAccount>,
        val morning: Morning? = null,
        val then: Answer? = null,
        val steps: List<Step>,
    )

    @Serializable
    private data class ExampleAccount(
        val name: String = "A",
        val rule: LimitRule,
        val balance: Int? = null,
        val highest: Int? = null,
        val lock: Int? = null,
        val dailyLoss: Int? = null,
        val typedRoom: Int? = null,
    )

    @Serializable
    private data class Morning(
        val loss: Int? = null,
        val trades: Int? = null,
        val promise: Promise? = null,
        val noTrade: Boolean = false,
    )

    @Serializable
    private data class Step(
        val trade: Int? = null,
        val want: Want? = null,
        val on: String = "A",
        /** What the trader types as the account's balance. */
        val balance: Int? = null,
        @SerialName("do") val action: Action? = null,
        val then: Answer? = null,
    )

    @Serializable
    private enum class Action {
        @SerialName("finish the walk") FinishWalk,
        @SerialName("undo the last trade") UndoTrade,
        @SerialName("stop for today") Stop,
        @SerialName("close the day") Close,
        @SerialName("start the next day") NextDay,
    }

    @Serializable
    private data class Answer(
        val page: String? = null,
        val left: Int? = null,
        val tradesLeft: Int? = null,
        val nearest: String? = null,
        val limit: Int? = null,
        val room: Int? = null,
    )

    /** 10:00 AM in New York, on a Monday. */
    private val firstMorning = Instant.parse("2027-01-04T15:00:00Z")

    @Test
    fun everyExampleDay() {
        val text = File("../../shared/example-days.json").readText()
        val days = Json.decodeFromString<ExampleFile>(text).days
        assertTrue(days.isNotEmpty())
        days.forEach(::play)
    }

    private fun play(day: Day) {
        val ledger = Ledger(null)
        ledger.change { book -> book.copy(accounts = day.accounts.map(::account)) }
        var now = firstMorning
        var checkIn = checkIn(day.morning, now)

        day.then?.let { check(it, ledger, checkIn, now, "${day.name}, in the morning") }
        day.steps.forEachIndexed { index, step ->
            now += Duration.ofMinutes(1)
            if (step.action == Action.NextDay) {
                now += Duration.ofDays(1)
                checkIn = checkIn(null, now)
            }
            take(step, ledger, checkIn, now)
            step.then?.let { check(it, ledger, checkIn, now, "${day.name}, step ${index + 1}") }
        }
    }

    private fun take(step: Step, ledger: Ledger, checkIn: CheckIn, now: Instant) {
        val today = TradingDay.at(now)
        step.trade?.let { result ->
            val account = ledger.accountNamed(step.on)
            val trade = Trade(at = now, day = today, result = result, account = account?.id, want = step.want)
            ledger.add(trade, checkIn.promise, now)
        }
        step.balance?.let { balance ->
            val account = checkNotNull(ledger.accountNamed("A"))
            ledger.update(account.id) { it.typeBalance(balance, closed = false, counts = true, now = now) }
        }
        when (step.action) {
            Action.FinishWalk -> ledger.change { it.copy(hold = null) }
            Action.UndoTrade -> ledger.remove(ledger.book.trades.last())
            Action.Stop -> ledger.stopForToday(today)
            Action.Close ->
                ledger.close(Closing(day = today, traded = true, kept = Limits.Kept, count = ledger.trades(today).size))
            Action.NextDay -> ledger.open(today)
            null -> Unit
        }
    }

    private fun check(answer: Answer, ledger: Ledger, checkIn: CheckIn, now: Instant, moment: String) {
        val today = TradingDay.at(now)
        val state = DayState.of(checkIn, ledger.book, today)
        val account = ledger.accountNamed("A")
        answer.page?.let { assertEquals(it, nameOf(state.page), moment) }
        answer.left?.let { assertEquals(it, state.left, "left: $moment") }
        answer.tradesLeft?.let { assertEquals(it, state.tradesLeft, "trades left: $moment") }
        answer.nearest?.let { assertEquals(it, state.nearest.nameInExample, moment) }
        answer.limit?.let { assertEquals(it, account?.limit, "limit: $moment") }
        answer.room?.let { assertEquals(it, account?.room(today), "room: $moment") }
    }

    /** The example days write names the way Swift does, starting small. */
    private val Enum<*>.nameInExample
        get() = name.replaceFirstChar(Char::lowercase)

    private fun nameOf(page: DayState.Page) =
        when (page) {
            is DayState.Page.NotCheckedIn -> "not checked in"
            DayState.Page.NotTrading -> "not trading"
            is DayState.Page.Holding -> "hold"
            DayState.Page.Open -> "open"
            is DayState.Page.Stopped -> "stopped: ${page.why.nameInExample}"
            DayState.Page.Closed -> "closed"
        }

    private fun account(example: ExampleAccount): PropAccount {
        example.typedRoom?.let {
            return PropAccount.told(example.name, it, firstMorning)
        }
        return PropAccount.new(
            name = example.name,
            start = 50_000,
            maxLoss = 2_000,
            rule = example.rule,
            lock = example.lock,
            dailyLoss = example.dailyLoss,
            balance = example.balance,
            highest = example.highest,
            now = firstMorning,
        )
    }

    /** Without a morning, the check-in was never signed. */
    private fun checkIn(morning: Morning?, now: Instant): CheckIn {
        val empty = CheckIn(day = TradingDay.at(now))
        if (morning == null) return empty
        val signed = empty.copy(signedAt = now, promise = morning.promise)
        if (morning.noTrade) return signed.copy(setup = Setup.None)
        return signed.copy(
            setup = Setup.FourHourGap,
            account = Account("A", 700),
            stop = if (morning.loss != null && morning.trades != null) Stop(morning.loss, morning.trades) else null,
        )
    }
}

package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Handled
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.Level
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Own
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.spoken
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** What Pit Boss is shown, and what it never is. */
class PitBossWordsTest {
    private val day = TradingDay.at()

    /** A morning with something in every private answer. */
    private val checkIn =
        CheckIn(
            day = day,
            sleep = Sleep.Under5,
            mood = Mood.Angry,
            push = Push.Money,
            argument = Argument.NotRight,
            keptGoing = true,
            body = Body.Drinking,
            keptGoingAfterBody = true,
            habit = Habit.Gym,
            habitAnswer = HabitAnswer.Done,
            account = Account("Topstep 50K Combine", 700),
            stop = Stop(300, 3),
            setup = Setup.Sweep,
            level = Level.AsiaHigh,
            promise = Promise.WalkAway,
            signedAt = Clock.now,
        )

    private fun write(
        subject: BossSubject,
        trades: List<Trade> = emptyList(),
        closing: Closing? = null,
        signed: CheckIn? = checkIn,
    ): String {
        val account = PropAccount.new("Topstep 50K Combine", 50_000, 2_000, LimitRule.Fixed)
        val ledger = Ledger(null)
        ledger.change { book ->
            book.copy(
                accounts = listOf(account),
                trades = trades.map { it.copy(account = account.id) },
                closings = listOfNotNull(closing),
            )
        }
        val words = PitBossWords(ledger, { signed }, { "10:07 AM" }).write(subject).spoken
        assertNothingPrivate(words)
        return words
    }

    /** The page promises these never leave the phone. */
    private fun assertNothingPrivate(words: String) {
        val never =
            listOf(
                "slept",
                "under 5",
                "angry",
                "need the money",
                "argued",
                "drinking",
                "gym",
                "hit me",
                "Topstep",
                "700",
            )
        for (word in never + "50,000") assertFalse(
            words.contains(word, ignoreCase = true),
            "$word in: $words",
        )
    }

    private fun closing(traded: Boolean) =
        Closing(
            day,
            traded = traded,
            kept = Limits.Kept.takeIf { traded },
            hit = Hit.Hard,
            note = "wait for it",
            logged = Limits.TooMany.takeIf { traded },
        )

    @Test
    fun aTradeReadsThePlanTheTradeAndTheOneBefore() {
        val first = Trade(result = -50, market = "ES", handled = Handled.LeftAlone)
        val second =
            Trade(
                result = -100,
                side = Side.Short,
                market = "MNQ",
                inPlan = false,
                tag = Tag.Chased,
                want = Want.NextSetup,
                note = "too early",
            )
        assertEquals(
            "I said I’d wait for a sweep of Asia high, then a 5-minute entry. I’d stop at $300 or 3 trades. " +
                "If I lost two in a row, I’d walk away for 15 minutes. " +
                "I lost $100 short MNQ. It was not in my plan. I chased it. I wanted my next setup. " +
                "My note: too early. The trade before it lost $50. " +
                "I logged it at 10:07 AM, trade 2 of 2 that day.",
            write(BossSubject.OneTrade(second.id), listOf(first, second)),
        )
    }

    @Test
    fun aTradeThatIsGoneHasNoWords() {
        assertEquals("", write(BossSubject.OneTrade("gone")))
    }

    @Test
    fun aStrategyOfTheirOwnSaysForItselfWhenToGetIn() {
        val trade = Trade(result = 80)
        val own = checkIn.copy(setup = Setup.Own, level = null, own = Own("1", "London sweep"))
        val words = write(BossSubject.OneTrade(trade.id), listOf(trade), signed = own)
        assertTrue(words.startsWith("I said I’d wait for London sweep. I’d stop at"), words)
    }

    @Test
    fun aClosedDayReadsItsTradesAndTheClose() {
        val trade = Trade(result = 80, market = "ES", handled = Handled.LeftAlone)
        val words = write(BossSubject.OneDay(day), listOf(trade), closing(traded = true))
        val expected =
            "I traded once. I made $80 long ES. It was in my plan. Once in, I left it alone. " +
                "At the close, I said I kept my limits, but took too many trades. Next time, wait for it."
        assertTrue(words.endsWith(expected), words)
        val quiet = write(BossSubject.OneDay(day), closing = closing(traded = false))
        assertTrue(quiet.endsWith("I didn’t trade. Next time, wait for it."), quiet)
    }

    @Test
    fun anOpenDayCannotBeAskedAbout() {
        assertEquals("", write(BossSubject.OneDay(day), listOf(Trade(result = 80))))
    }

    @Test
    fun aVeryLongDayIsCutAndSaysSo() {
        val trades =
            List(40) {
                Trade(result = -10, inPlan = false, tag = Tag.Chased, note = "why ".repeat(40))
            }
        val words = write(BossSubject.OneDay(day), trades, closing(traded = true))
        assertTrue(words.length <= PitBoss.CHARACTER_LIMIT)
        assertTrue(
            Regex("After that I took \\d+ more trades, for −\\$").containsMatchIn(words),
            words,
        )
    }
}

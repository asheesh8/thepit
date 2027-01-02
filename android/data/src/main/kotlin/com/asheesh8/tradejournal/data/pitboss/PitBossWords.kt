package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.rules.waitingFor
import java.time.Instant
import kotlin.math.abs

/**
 * Exactly what Pit Boss gets, in the trader's own sentence. The page shows these words and sends these words. Check-in
 * answers about sleep, mood, arguments and being sober or sick are left out, and so are account names and how the day
 * hit them at the close.
 */
class PitBossWords(
    private val ledger: Ledger,
    private val findCheckIn: (TradingDay) -> CheckIn?,
    /** "10:07 AM", the way this phone writes it. */
    private val writeTime: (Instant) -> String,
) {
    /** Empty when there is nothing to ask about: the trade is gone, or the day isn't closed. */
    fun write(subject: BossSubject): List<Phrase> =
        when (subject) {
            is BossSubject.OneTrade ->
                ledger.book.trades.firstOrNull { it.id == subject.id }?.let(::writeTrade).orEmpty()
            is BossSubject.OneDay -> writeDay(subject.day)
        }

    private fun writeTrade(trade: Trade): List<Phrase> {
        val dayTrades = ledger.trades(trade.day)
        val index = dayTrades.indexOfFirst { it.id == trade.id }
        val before = if (index > 0) resultBefore(dayTrades[index - 1]) else emptyList()
        val place =
            listOf(
                app("I logged it at"),
                mine("${writeTime(trade.at)},"),
                app("trade"),
                mine("${index + 1} of ${dayTrades.size}"),
                app("that day."),
            )
        return signedPlan(trade.day) + trade.withNote + before + place
    }

    /** Losing the trade before is often why the next one was chased. */
    private fun resultBefore(trade: Trade): List<Phrase> {
        val amount = abs(trade.result).dollars
        val result = if (trade.result == 0) "broke even." else if (trade.lost) "lost $amount." else "made $amount."
        return listOf(app("The trade before it"), mine(result))
    }

    /** A very long day is cut at the end, and says so, because the server reads only so much. */
    private fun writeDay(day: TradingDay): List<Phrase> {
        val closing = ledger.closing(day) ?: return emptyList()
        val trades = ledger.trades(day)
        for (shownCount in trades.size downTo 0) {
            val words = signedPlan(day) + whatWasTraded(trades, shownCount, closing) + closing.withoutTheHit
            if (words.spoken.length <= PitBoss.CHARACTER_LIMIT) return words
        }
        return emptyList()
    }

    private fun whatWasTraded(
        trades: List<Trade>,
        shownCount: Int,
        closing: Closing,
    ): List<Phrase> {
        if (trades.isEmpty()) return whatHappenedWithoutTrades(closing)
        val leftOut = trades.drop(shownCount)
        val rest =
            if (leftOut.isEmpty()) emptyList()
            else
                listOf(
                    app("After that I took"),
                    mine("${leftOut.size.of("more trade")},"),
                    app("for"),
                    mine("${leftOut.net.signedDollars}."),
                )
        val shown = trades.take(shownCount).flatMap { it.withNote }
        return listOf(app("I traded"), mine("${trades.size.times}.")) + shown + rest
    }

    private fun whatHappenedWithoutTrades(closing: Closing): List<Phrase> {
        val words =
            if (closing.traded) listOf(app("I traded, and didn’t log it.")) else listOf(app("I"), mine("didn’t trade."))
        val waited = closing.waited ?: return words
        return words + listOf(app("My setup"), mine("${waited.label}."))
    }

    private fun signedPlan(day: TradingDay): List<Phrase> =
        findCheckIn(day)?.onlyThePlan ?: listOf(app("I"), mine("didn’t check in."))
}

private val Trade.withNote: List<Phrase>
    get() = if (note.isEmpty()) sentence else sentence + listOf(app("My note:"), mine(note.ended))

private val Closing.withoutTheHit: List<Phrase>
    get() = buildList {
        if (result.isNotEmpty()) addAll(listOf(app("At the close, I")) + result)
        val promised = goalNote
        val kept = goal
        if (promised != null && kept != null)
            addAll(
                listOf(
                    app("I’d told myself"),
                    mine("${promised.unended},"),
                    app("and"),
                    mine("${kept.label}."),
                )
            )
        if (note.isNotEmpty()) addAll(listOf(app("Next time,"), mine(note.ended)))
    }

/** The plan signed that morning, and nothing about how they were. */
private val CheckIn.onlyThePlan: List<Phrase>
    get() {
        val setupWords = waitingFor ?: return listOf(app("I said I"), mine("wouldn’t trade."))
        return buildList {
            add(app("I said I’d wait for"))
            // A strategy of their own says for itself when to get in.
            if (setup == Setup.Own) add(mine(setupWords.ended))
            else addAll(listOf(mine("$setupWords,"), app("then a"), mine("$entryMinutes-minute entry.")))
            stop?.let { addAll(listOf(app("I’d stop at"), mine("${it.label}."))) }
            promise?.let {
                addAll(listOf(app("If I lost two in a row, I’d"), mine("${it.words}.")))
            }
        }
    }

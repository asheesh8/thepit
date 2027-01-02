package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.log.TradeRow
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.pitboss.BossButton
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.net
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.stacked
import com.asheesh8.tradejournal.today.long

/** One thing they signed, and what came of it. */
private class Held(val said: String, val did: String, val broke: Boolean)

/** What was said that morning against what was done. */
private fun Pit.held(day: TradingDay): List<Held> {
    val checkIn = checkIn(day) ?: return emptyList()
    val trades = ledger.trades(day)
    val waitingFor =
        checkIn.waitingFor
            ?: return listOf(
                Held(
                    "No trades",
                    if (trades.isEmpty()) "Took none" else "Took ${trades.size}",
                    broke = trades.isNotEmpty(),
                )
            )
    val waited = heldToWaiting(waitingFor, trades, ledger.closing(day))
    val stop = checkIn.stop ?: return listOf(waited)
    return listOf(heldToCount(stop, trades), heldToLoss(stop, trades), waited) +
        listOfNotNull(checkIn.promise?.let { heldToPromise(it, day, trades) })
}

private fun heldToCount(stop: Stop, trades: List<Trade>) =
    Held(
        said = "${stop.trades.of("trade")} at most",
        did = if (trades.isEmpty()) "Took none" else "Took ${trades.size}",
        broke = trades.size > stop.trades,
    )

private fun heldToLoss(stop: Stop, trades: List<Trade>): Held {
    val worst = -trades.low
    val did =
        when {
            worst == 0 -> "Lost nothing"
            trades.net == trades.low -> "Lost ${worst.dollars}"
            else -> "Was down ${worst.dollars}"
        }
    return Held("Lose ${stop.loss.dollars} at most", did, broke = Closing.broken(trades, stop) == Limits.PastLoss)
}

private fun heldToWaiting(waitingFor: String, trades: List<Trade>, closing: Closing?): Held {
    val inPlan = trades.count { it.inPlan }
    val did =
        when {
            trades.isEmpty() -> closing?.waited?.let { "It ${it.label}" } ?: "Didn’t trade"
            inPlan == trades.size -> "Waited"
            inPlan == 0 -> "Didn’t wait"
            else -> "Waited ${inPlan.times}"
        }
    return Held("Wait for $waitingFor", did, broke = inPlan < trades.size)
}

private fun Pit.heldToPromise(promise: Promise, day: TradingDay, trades: List<Trade>): Held {
    val lostTwice = trades.zipWithNext().any { (first, second) -> first.lost && second.lost }
    val minutesAway = ledger.minutesAway(day)
    val did =
        when {
            !lostTwice -> "Never lost two in a row"
            minutesAway == null -> "Didn’t trade again"
            promise == Promise.StopForDay -> "Kept trading"
            else -> "Back in ${maxOf(1, minutesAway).of("minute")}"
        }
    val cameBackEarly = promise == Promise.StopForDay || promise == Promise.WalkAway && (minutesAway ?: 0) < 15
    val said = if (promise == Promise.WalkAway) "Walk away" else promise.words.replaceFirstChar(Char::uppercase)
    return Held("$said after two losses", did, broke = lostTwice && minutesAway != null && cameBackEarly)
}

/** One day: what was said beside what was done. Its trades, its check-in and its close each open. */
@Composable
fun DayView(day: TradingDay) {
    val pit = LocalPit.current
    val trades = pit.ledger.trades(day)
    val closing = pit.ledger.closing(day)
    val canClose = closing == null && day == pit.unclosed
    Screen(
        top = {
            Behind()
            Heading(day.name, day.long)
        },
        panel = {
            BossButton(BossSubject.OneDay(day))
            if (canClose) {
                Button("Close ${day.name}") { pit.page = Page.Close(day) }
                Gap(4)
            }
        },
    ) {
        Ground {
            val held = pit.held(day)
            Block {
                if (held.isEmpty()) Said("I didn’t check in, so there’s nothing to hold this day to.")
                else SaidAndDid(held)
            }
            val rows =
                listOfNotNull(
                    if (trades.isEmpty()) null
                    else Triple(trades.size.of("trade"), trades.net.signedDollars, Page.DayTrades(day)),
                    if (pit.checkIn(day) == null) null else Triple("My check-in", "", Page.Signed(day)),
                    if (closing == null) null else Triple("How I closed it", "", Page.DayClose(day)),
                )
            if (rows.isNotEmpty())
                Block {
                    rows.forEachIndexed { i, (name, value, page) ->
                        Detail(name, value, first = i == 0) { pit.open(page) }
                    }
                }
        }
    }
}

@Composable
private fun SaidAndDid(held: List<Held>) {
    val surface = LocalSurface.current
    if (!stacked)
        Ink(surface.soft) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp), Arrangement.spacedBy(12.dp)) {
                Box(Modifier.weight(1f)) { Short("What I said", 15) }
                Box(Modifier.weight(1f)) { Short("What I did", 15) }
            }
        }
    held.forEachIndexed { i, row ->
        if (i > 0 || !stacked) Hair()
        val did =
            @Composable { Ink(if (row.broke) surface.mark else surface.ink) { Label(row.did, 18, weight = Bold) } }
        val line = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}
        val inside = Modifier.padding(horizontal = 14.dp, vertical = 12.dp)
        if (stacked)
            Column(line.then(inside)) {
                Label(row.said, 18, weight = Regular)
                did()
            }
        else
            Row(line.heightIn(min = 68.dp).then(inside), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Label(row.said, 18, Modifier.weight(1f), weight = Regular)
                Box(Modifier.weight(1f)) { did() }
            }
    }
}

/** A day's trades as steps against its stop, then one by one. */
@Composable
fun DayTradesView(day: TradingDay) {
    val pit = LocalPit.current
    val trades = pit.ledger.trades(day)
    Screen({
        Behind()
        Heading("${trades.size.of("trade")}, ${trades.net.signedDollars}")
    }) {
        Ground {
            if (trades.isNotEmpty()) {
                Block {
                    DaySteps(
                        trades,
                        pit.checkIn(day)?.stop?.loss,
                        Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    )
                }
                Block {
                    trades.forEachIndexed { i, trade ->
                        if (i > 0) Hair()
                        TradeRow(trade)
                    }
                }
            }
        }
    }
}

/** What they said at the close. */
@Composable
fun DayCloseView(day: TradingDay) {
    val closing = LocalPit.current.ledger.closing(day)
    Screen({
        Behind()
        Heading("How I closed it")
    }) {
        Ground {
            val answers = closing?.let(::answersAtTheClose).orEmpty()
            Block {
                if (answers.isEmpty()) Said("I wrote nothing more.")
                answers.forEachIndexed { i, (name, words) -> Told(name, words, first = i == 0) }
            }
        }
    }
}

private fun answersAtTheClose(closing: Closing): List<Pair<String, String>> {
    val goal = closing.goal?.let { " I ${it.label}." }.orEmpty()
    return listOfNotNull(
        closing.kept?.let { "I said I" to it.label },
        closing.hit?.let { "It hit me" to it.label },
        closing.goalNote?.let { "I’d told myself" to "${it.ended}$goal" },
        closing.note.ifEmpty { null }?.let { "I told myself next time" to it },
    )
}

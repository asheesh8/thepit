package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Drawn
import com.asheesh8.tradejournal.shared.LocalLook
import kotlin.math.floor
import kotlin.math.max

/** A day's trades in order, as steps against that day's stop. A step that wasn't in the plan is red. */
@Composable
fun DaySteps(trades: List<Trade>, stop: Int?, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    if (trades.isEmpty()) return
    val says =
        "My trades in order: " +
            trades.joinToString(", ") { it.result.signedDollars + if (it.inPlan) "" else " not in the plan" } +
            if (stop != null) ". My stop was ${stop.dollars}." else "."
    Drawn(124f, says, modifier, grows = 0.3f) {
        val sums = trades.runningFold(0) { sum, trade -> sum + trade.result }
        val floor = -(stop ?: 0)
        val low = minOf(sums.min(), floor, -1)
        val high = maxOf(sums.max(), 0)
        val top = 20f * grow
        val bottom = height - 10f
        fun y(value: Int) = top + (bottom - top) * (high - value) / (high - low).toFloat()
        // The last number stands to the right of its step, so leave room for it.
        val room = 78f * grow
        val each = (width - room) / trades.size
        line(0f, y(0), width, y(0), look.line)
        if (stop != null) line(0f, y(floor), width, y(floor), look.mark, 1.2f, dots = true)
        trades.forEachIndexed { i, trade ->
            val turn = i * each + each / 2
            val before = y(sums[i])
            val after = y(sums[i + 1])
            line(i * each, before, turn, before, look.ink, 2f)
            line(
                turn,
                minOf(before, after) - 1,
                turn,
                maxOf(before, after) + 1,
                if (trade.inPlan) look.ink else look.mark,
                5f,
            )
            line(turn, after, (i + 1) * each, after, look.ink, 2f)
        }
        if (each > 58 * grow)
            trades.forEachIndexed { i, trade ->
                say(
                    i * each + each / 2 + 8,
                    (y(sums[i]) + y(sums[i + 1])) / 2 + 5,
                    trade.result.signedDollars,
                    15f,
                    if (trade.inPlan) look.ink else look.mark,
                    Bold,
                    at = 0f,
                )
            }
        say(width, y(0) - 6, "even", 13f, at = 1f)
        if (stop != null) say(width, y(floor) - 6, "my stop, ${stop.dollars}", 13f, look.mark, at = 1f)
    }
}

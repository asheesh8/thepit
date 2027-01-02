package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Drawn
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Medium
import kotlin.math.max

/** How much of an account's room is left, as a dark part of a gray line. The words beside it say the same. */
@Composable
fun RoomBar(left: Float, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    Box(modifier.fillMaxWidth().height(8.dp).background(look.line)) {
        Box(Modifier.fillMaxWidth(left.coerceIn(0f, 1f)).height(8.dp).background(look.ink))
    }
}

/**
 * An account from where it fails to where it passes, one tick for every $100. The room that is gone is red, up to its
 * best close.
 */
@Composable
fun AccountScale(fails: Int, now: Int, high: Int, passes: Int?, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    val end = max(passes ?: high, now)
    if (end <= fails) return
    Drawn(
        64f,
        "It fails at ${fails.dollars}. It’s at ${now.dollars}." +
            if (passes != null) " It passes at ${passes.dollars}." else "",
        modifier,
    ) {
        val step =
            listOf(100, 200, 500, 1000, 2500, 5000, 10000).firstOrNull { (end - fails) / it <= 60 }
                ?: ((end - fails) / 60)
        fun at(value: Int) = 2 + (width - 4) * (value - fails) / (end - fails).toFloat()
        val y = 14 * (grow - 1) * 1f
        var value = Math.floorDiv(fails + step - 1, step) * step
        while (value <= end) {
            line(
                at(value),
                y + 31,
                at(value),
                y + 31 + if (value % (step * 10) == 0) 13 else if (value % (step * 5) == 0) 10 else 5,
                if (value in (now + 1)..high) look.mark else if (value <= now) look.ink else look.soft,
                if (value % (step * 5) == 0) 1.5f else 0.9f,
            )
            value += step
        }
        val best = high.coerceIn(now, end)
        box(at(fails), y + 20, at(now) - at(fails), 8f)
        box(at(now), y + 22.5f, at(best) - at(now), 3f, look.mark)
        line(at(fails), y + 16, at(fails), y + 46, look.mark, 3f)
        line(at(now), y + 12, at(now), y + 46, look.ink, 2f)
        line(at(end), y + 16, at(end), y + 46, look.soft, 1.5f)
        val here = say(at(now), y + 9, "now", 13f, look.ink, Bold)
        if (best > now) {
            val wide = measure("highest close", 12f)
            if (at(best) - wide / 2 > here.endInclusive + 8) say(at(best), y + 14, "highest close")
        }
        val low = y + 60 + 3 * (grow - 1)
        val left = say(0f, low, "fails ${fails.balanceOf()}", 13f, look.mark, Medium, at = 0f)
        val right = if (passes != null) "passes ${passes.dollars}" else "best close ${high.dollars}"
        if (left.endInclusive + 10 < width - measure(right, 13f)) say(width, low, right, 13f, at = 1f)
    }
}

private fun Int.balanceOf() = if (this < 0) "−${(-this).dollars}" else dollars

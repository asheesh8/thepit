package com.asheesh8.tradejournal.market

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.opens
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Drawn
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.stacked
import java.time.Duration
import java.time.Instant
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** "6 PM", or "18:00" on a phone that counts to 24. The same clock as every other time in the app: the phone's own. */
private fun hour(at: Instant, time: (Instant) -> String) = time(at).replace(Regex(":00(?=\\s)"), "")

/** "London is open until 11:30 AM." */
@Composable
private fun sessionsSaid(day: TradingDay, now: Instant): String {
    val time = LocalPlatform.current::time
    val open = Session.entries.mapNotNull { session -> session.isOpen(now)?.let { session to it } }
    if (open.isNotEmpty())
        return open.joinToString(" ") { (session, hours) -> "${session.title} is open until ${time(hours.closes)}." }
    val next =
        Session.entries
            .mapNotNull { session -> session.hours(day)?.takeIf { it.opens > now }?.let { session to it } }
            .minByOrNull { it.second.opens }
    return if (next == null) "All three sessions are closed."
    else "${next.first.title} opens at ${time(next.second.opens)}."
}

/** The whole futures day on one dial. */
@Composable
fun SessionDial(day: TradingDay, now: Instant, releases: List<Instant>, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    val said = sessionsSaid(day, now)
    val time = LocalPlatform.current::time
    val shown = time(now)
    val from = day.opens
    val line =
        Session.entries
            .mapNotNull { session -> session.isOpen(now)?.let { session to it.closes } }
            .minByOrNull { it.second }
    val left =
        if (line == null) "All closed"
        else
            Duration.between(now, line.second).toMinutes().let { m ->
                (if (m >= 60) "${m / 60} h " else "") + "${m % 60} min of ${line.first.title} left"
            }
    // There is no room for large words in the middle, so then they go under it.
    val under = stacked
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        BoxWithConstraints(contentAlignment = Alignment.Center) {
            val side = minOf(336.dp, maxWidth)
            Drawn(
                side.value,
                "$shown. A dial from ${hour(from, time)} to ${hour(from.plusSeconds(86400), time)}. $said",
                Modifier.width(side),
                grows = 0f,
            ) {
                val c = width / 2
                // The ring leaves room for the hours at its sides, on a small phone too.
                val k = width / 336 * 0.91f
                fun turn(time: Instant) = Duration.between(from, time).toMinutes() / 1440f
                fun x(r: Float, turn: Float) = c + r * k * sin(turn * 2 * PI).toFloat()
                fun y(r: Float, turn: Float) = c - r * k * cos(turn * 2 * PI).toFloat()
                fun ray(turn: Float, r1: Float, r2: Float, color: Color, wide: Float) =
                    line(x(r1, turn), y(r1, turn), x(r2, turn), y(r2, turn), color, wide)
                for (hour in 0 until 24) {
                    val hasName = hour % 6 == 0
                    ray(
                        hour / 24f,
                        140f,
                        if (hasName) 127f else 133f,
                        if (hasName) look.ink else look.soft,
                        if (hasName) 2f else 1.2f,
                    )
                }
                say(c, 18f, hour(from, time))
                say(c, width - 6, hour(from.plusSeconds(43200), time))
                say(width - 4, c + 4, hour(from.plusSeconds(21600), time), 11f / grow, at = 1f)
                say(4f, c + 4, hour(from.plusSeconds(64800), time), 11f / grow, at = 0f)
                for (session in Session.entries) session.hours(day)?.let { open ->
                    arc(
                        c,
                        (if (session == Session.NewYork) 103f else 117f) * k,
                        turn(open.opens) * 360 - 90,
                        (turn(open.closes) - turn(open.opens)) * 360,
                        if (now >= open.closes) look.panelLine else look.ink,
                        10f,
                    )
                }
                for (release in releases) dot(x(87f, turn(release)), y(87f, turn(release)), 3f)
                // The hand stops outside the dots, so one that is due now still reads as its own mark.
                if (turn(now) in 0f..1f) ray(turn(now), 146f, 95f, look.mark, 2.5f)
                // "8:50 AM", or "08:50" on a phone that counts to 24.
                val clock = shown.substringBefore(' ')
                val half = shown.substringAfter(' ', "")
                val baseline = c + if (under) 14 else 4
                val halfWide = if (half.isEmpty()) 0f else measure(half, 14f / grow, Bold) + 4
                val digits = say(c - halfWide / 2, baseline, clock, 46f / grow, look.ink, Bold)
                if (half.isNotEmpty()) say(digits.endInclusive + 4, baseline, half, 14f / grow, look.ink, Bold, at = 0f)
                if (!under) say(c, c + 26, left, 14f / grow)
            }
        }
        if (under) Label(left, 16, Modifier.padding(horizontal = 14.dp).padding(bottom = 10.dp))
    }
}

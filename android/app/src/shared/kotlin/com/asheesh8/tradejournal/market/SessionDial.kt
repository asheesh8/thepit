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
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Pen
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

/** "1 h 20 min of London left", for the session that closes first. */
private fun sayWhatIsLeft(now: Instant): String {
    val (session, closes) =
        Session.entries
            .mapNotNull { session -> session.isOpen(now)?.let { session to it.closes } }
            .minByOrNull { it.second } ?: return "All closed"
    val minutes = Duration.between(now, closes).toMinutes()
    val hours = if (minutes >= 60) "${minutes / 60} h " else ""
    return "$hours${minutes % 60} min of ${session.title} left"
}

/** The whole futures day on one dial. */
@Composable
fun SessionDial(day: TradingDay, now: Instant, releases: List<Instant>, modifier: Modifier = Modifier) {
    val said = sessionsSaid(day, now)
    val time = LocalPlatform.current::time
    val from = day.opens
    val left = sayWhatIsLeft(now)
    // There is no room for large words in the middle, so then they go under it.
    val under = stacked
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        BoxWithConstraints(contentAlignment = Alignment.Center) {
            val side = minOf(336.dp, maxWidth)
            Drawn(
                side.value,
                "${time(now)}. A dial from ${hour(from, time)} to ${hour(from.plusSeconds(86400), time)}. $said",
                Modifier.width(side),
                grows = 0f,
            ) {
                with(Dial(this, from)) {
                    drawHours(time)
                    drawSessions(day, now)
                    drawReleases(releases)
                    drawHand(now)
                    drawClock(time(now), if (under) null else left)
                }
            }
        }
        if (under) Label(left, 16, Modifier.padding(horizontal = 14.dp).padding(bottom = 10.dp))
    }
}

/** Draws on a ring that starts at the top when the futures day opens, and is round 24 hours later. */
private class Dial(private val pen: Pen, private val opens: Instant) {
    private val look = pen.look
    private val center = pen.width / 2

    /** The ring leaves room for the hours at its sides, on a small phone too. */
    private val scale = pen.width / 336 * 0.91f

    private fun turn(time: Instant) = Duration.between(opens, time).toMinutes() / 1440f

    private fun x(radius: Float, turn: Float) = center + radius * scale * sin(turn * 2 * PI).toFloat()

    private fun y(radius: Float, turn: Float) = center - radius * scale * cos(turn * 2 * PI).toFloat()

    private fun drawRay(turn: Float, from: Float, to: Float, color: Color, wide: Float) =
        pen.line(x(from, turn), y(from, turn), x(to, turn), y(to, turn), color, wide)

    /** A mark for each hour, and the name of every sixth. */
    fun drawHours(time: (Instant) -> String) {
        for (hour in 0 until 24) {
            if (hour % 6 == 0) drawRay(hour / 24f, 140f, 127f, look.ink, 2f)
            else drawRay(hour / 24f, 140f, 133f, look.soft, 1.2f)
        }
        fun name(hours: Long) = hour(opens.plusSeconds(hours * 3600), time)
        val small = 11f / pen.grow
        pen.say(center, 18f, name(0))
        pen.say(center, pen.width - 6, name(12))
        pen.say(pen.width - 4, center + 4, name(6), small, at = 1f)
        pen.say(4f, center + 4, name(18), small, at = 0f)
    }

    fun drawSessions(day: TradingDay, now: Instant) {
        for (session in Session.entries) {
            val open = session.hours(day) ?: continue
            pen.arc(
                center,
                (if (session == Session.NewYork) 103f else 117f) * scale,
                turn(open.opens) * 360 - 90,
                (turn(open.closes) - turn(open.opens)) * 360,
                if (now >= open.closes) look.panelLine else look.ink,
                10f,
            )
        }
    }

    fun drawReleases(releases: List<Instant>) {
        for (release in releases) pen.dot(x(87f, turn(release)), y(87f, turn(release)), 3f)
    }

    /** It stops outside the dots, so one that is due now still reads as its own mark. */
    fun drawHand(now: Instant) {
        if (turn(now) in 0f..1f) drawRay(turn(now), 146f, 95f, look.mark, 2.5f)
    }

    /** "8:50 AM", or "08:50" on a phone that counts to 24, and what is [left] under it. */
    fun drawClock(shown: String, left: String?) {
        val small = 14f / pen.grow
        val clock = shown.substringBefore(' ')
        val half = shown.substringAfter(' ', "")
        val baseline = center + if (left == null) 14 else 4
        val halfWide = if (half.isEmpty()) 0f else pen.measure(half, small, Bold) + 4
        val digits = pen.say(center - halfWide / 2, baseline, clock, 46f / pen.grow, look.ink, Bold)
        if (half.isNotEmpty()) pen.say(digits.endInclusive + 4, baseline, half, small, look.ink, Bold, at = 0f)
        if (left != null) pen.say(center, center + 26, left, small)
    }
}

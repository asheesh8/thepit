package com.asheesh8.tradejournal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.newYork
import com.asheesh8.tradejournal.rules.opens
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.session
import com.asheesh8.tradejournal.rules.signedDollars
import java.time.Duration
import java.time.Instant
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.sin

// Pictures of what the trader wrote down: the stop, the day, the account, the plan. None of them is there for its
// looks, so
// each is drawn from what is saved, and is left out when that isn't known. Each is read out as one sentence.

/**
 * Draws in dp, in the colors of what it stands on. Its words grow a little with the phone's text size, and the room for
 * them too.
 */
private class Pen(
    private val scope: DrawScope,
    private val measurer: TextMeasurer,
    private val words: TextStyle,
    val grow: Float,
    val look: Look,
) {
    val width = scope.size.width / scope.density
    val height = scope.size.height / scope.density

    private fun Float.px() = this * scope.density

    fun line(
        x1: Float,
        y1: Float,
        x2: Float,
        y2: Float,
        color: Color = look.ink,
        wide: Float = 1f,
        dots: Boolean = false,
    ) =
        scope.drawLine(
            color,
            Offset(x1.px(), y1.px()),
            Offset(x2.px(), y2.px()),
            wide.px(),
            pathEffect = if (dots) PathEffect.dashPathEffect(floatArrayOf(3f.px(), 4f.px())) else null,
        )

    fun box(x: Float, y: Float, w: Float, h: Float, color: Color = look.ink) =
        scope.drawRect(color, Offset(x.px(), y.px()), Size(w.px(), h.px()))

    fun arrow(x: Float, y: Float, half: Float, tall: Float, color: Color = look.ink) =
        scope.drawPath(
            Path().apply {
                moveTo((x - half).px(), y.px())
                lineTo((x + half).px(), y.px())
                lineTo(x.px(), (y + tall).px())
                close()
            },
            color,
        )

    fun arc(center: Float, radius: Float, from: Float, sweep: Float, color: Color, wide: Float) =
        scope.drawArc(
            color,
            from,
            sweep,
            false,
            Offset((center - radius).px(), (center - radius).px()),
            Size(radius.px() * 2, radius.px() * 2),
            style = Stroke(wide.px()),
        )

    fun dot(x: Float, y: Float, radius: Float) = scope.drawCircle(look.ink, radius.px(), Offset(x.px(), y.px()))

    private fun laid(text: String, size: Float, weight: FontWeight, color: Color) =
        measurer.measure(
            text,
            words.copy(fontSize = with(scope) { (size * grow).dp.toSp() }, fontWeight = weight, color = color),
            softWrap = false,
            maxLines = 1,
        )

    fun measure(text: String, size: Float, weight: FontWeight = Medium) =
        laid(text, size, weight, look.ink).size.width / scope.density

    /**
     * [y] is the line the letters stand on, and [at] how much of the words is left of [x]. They never leave the
     * picture. Gives back where they begin and end.
     */
    fun say(
        x: Float,
        y: Float,
        text: String,
        size: Float = 12f,
        color: Color = look.soft,
        weight: FontWeight = Medium,
        at: Float = 0.5f,
        loose: Boolean = false,
    ): ClosedFloatingPointRange<Float> {
        val laid = laid(text, size, weight, color)
        val wide = laid.size.width / scope.density
        val left = (x - wide * at).let { if (loose) it else it.coerceIn(0f, max(0f, width - wide)) }
        scope.drawText(laid, topLeft = Offset(left.px(), y.px() - laid.firstBaseline))
        return left..(left + wide)
    }
}

@Composable
private fun Drawn(
    height: Float,
    says: String,
    modifier: Modifier = Modifier,
    /** How much taller it is when words grow. */
    grows: Float = 0.5f,
    draw: Pen.() -> Unit,
) {
    val measurer = rememberTextMeasurer()
    val look = LocalLook.current
    val words = style(12.sp, Medium)
    val grow = LocalDensity.current.fontScale.coerceIn(1f, 1.35f)
    Canvas(
        modifier.fillMaxWidth().height((height * (1 + (grow - 1) * grows)).dp).semantics { contentDescription = says }
    ) {
        Pen(this, measurer, words, grow, look).draw()
    }
}

private infix fun ClosedFloatingPointRange<Float>.hits(other: ClosedFloatingPointRange<Float>) =
    start < other.endInclusive + 6 && other.start < endInclusive + 6

/** How many dollars apart the ruler's marks are, and after how many of them a tall one comes. */
private class RulerMarks(val step: Int, val tallEvery: Int)

private val rulerMarks =
    listOf(
        RulerMarks(5, 5),
        RulerMarks(10, 5),
        RulerMarks(25, 4),
        RulerMarks(50, 4),
        RulerMarks(100, 5),
        RulerMarks(250, 4),
        RulerMarks(500, 4),
        RulerMarks(1000, 5),
    )
private const val MOST_MARKS = 16

/** The day's stop as a ruler without numbers. What is gone is red, and an arrow stands at what is left. */
@Composable
fun StopRuler(stop: Int, left: Int, modifier: Modifier = Modifier) {
    val look = LocalLook.current
    Drawn(30f, "${left.dollars} left of my ${stop.dollars} stop.", modifier, grows = 0f) {
        val marks = rulerMarks.firstOrNull { stop / it.step <= MOST_MARKS } ?: RulerMarks(stop / MOST_MARKS, 4)
        val top = 11f
        fun place(dollars: Int) = 1 + (width - 2) * dollars / stop
        fun mark(dollars: Int, tall: Boolean) {
            val color = if (dollars > left) look.mark else look.ink
            line(place(dollars), top, place(dollars), top + if (tall) 14 else 8, color, if (tall) 1.6f else 1f)
        }
        for (i in 0..(stop - 1) / marks.step) mark(i * marks.step, tall = i % marks.tallEvery == 0)
        mark(stop, tall = true)
        if (left < stop) arrow(place(left), 0f, 5f, 8f)
    }
}

/** "6 PM", or "18:00" on a phone that counts to 24. The same clock as every other time in the app: the phone's own. */
private fun hour(at: Instant, time: (Instant) -> String) = time(at).replace(Regex(":00(?=\\s)"), "")

/** "London is open until 11:30 AM." */
@Composable
fun sessionsSaid(day: TradingDay, now: Instant): String {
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
                        (if (session == Session.newYork) 103f else 117f) * k,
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

/** What was signed, as a slip: a name and an answer on each line, and one short bar for every answer. */
@Composable
fun Slip(
    title: String,
    time: String,
    rows: List<Pair<String, String>>,
    bars: Int,
    number: Int,
    open: (() -> Unit)? = null,
) {
    val look = LocalLook.current
    val body: @Composable () -> Unit = {
        On(look.onCard) {
            Column(Modifier.fillMaxWidth().background(look.card).border(1.dp, look.line)) {
                Row(
                    Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 9.dp, bottom = 8.dp),
                    Arrangement.spacedBy(10.dp),
                    Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) { Short(title, 17, weight = Bold) }
                    Ink(look.soft) { Short(time, 15) }
                    if (open != null) Chevron()
                }
                Box(Modifier.fillMaxWidth().height(2.dp).background(look.ink))
                Column(Modifier.padding(top = 5.dp, bottom = 7.dp)) {
                    for ((name, answer) in rows) {
                        if (stacked)
                            Column(Modifier.padding(horizontal = 14.dp, vertical = 5.dp)) {
                                Ink(look.soft) { Label(name, 15) }
                                Label(answer, 17, weight = Bold)
                            }
                        else
                            Row(
                                Modifier.padding(horizontal = 14.dp).heightIn(min = 29.dp),
                                Arrangement.spacedBy(8.dp),
                                Alignment.CenterVertically,
                            ) {
                                Ink(look.soft) { Box(Modifier.width(92.dp)) { Short(name, 15) } }
                                Label(answer, 17, Modifier.weight(1f), Bold)
                            }
                    }
                }
                // Where it would be torn off.
                Box(
                    Modifier.fillMaxWidth().height(13.dp).drawBehind {
                        val y = center.y
                        val round = 6.5.dp.toPx()
                        val edge = Stroke(1.dp.toPx())
                        drawLine(
                            look.panelLine,
                            Offset(round, y),
                            Offset(size.width - round, y),
                            2.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 2.dp.toPx())),
                        )
                        for (x in listOf(0f, size.width)) {
                            drawCircle(look.ground, round, Offset(x, y))
                            drawArc(
                                look.line,
                                if (x == 0f) -90f else 90f,
                                180f,
                                false,
                                Offset(x - round, y - round),
                                Size(round * 2, round * 2),
                                style = edge,
                            )
                        }
                    }
                )
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp).padding(bottom = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Canvas(Modifier.weight(1f).height(4.dp)) {
                        for (i in 0 until bars) drawRect(
                            look.ink,
                            Offset(i * 15.dp.toPx(), 0f),
                            Size(11.dp.toPx(), 3.5.dp.toPx()),
                        )
                    }
                    Ink(look.soft) { Short("Check-in no. $number", 14) }
                }
            }
        }
    }
    if (open == null) Box(Modifier.semantics(mergeDescendants = true) {}) { body() }
    else
        Tap(
            open,
            Modifier.fillMaxWidth(),
            says = "$title, $time. " + rows.joinToString(". ") { "${it.first}: ${it.second}" },
        ) {
            Box(Modifier.clearAndSetSemantics {}) { body() }
        }
}

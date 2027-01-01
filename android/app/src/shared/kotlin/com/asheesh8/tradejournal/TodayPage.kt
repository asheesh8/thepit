package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.wait
import com.asheesh8.tradejournal.rules.waitingFor
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/**
 * How Today looks in every state: one large thing a little above the middle, and one line at the bottom that opens the
 * rest. Empty space is left empty.
 */
@Composable
fun TodayPage(
    panel: @Composable ColumnScope.() -> Unit,
    /** The one line above the panel. */
    line: @Composable () -> Unit = {},
    /** Small words that stand just above that line. */
    aside: @Composable () -> Unit = {},
    main: @Composable ColumnScope.() -> Unit,
) {
    val day = LocalPit.current.day
    Screen(top = { TitleBar(day.name) }, panel = panel) {
        Column {
            BoxWithConstraints(Modifier.weight(1f)) {
                // On a small phone the space above goes before anything has to scroll.
                val spaceAbove = ((maxHeight - 300.dp) * 0.4f).coerceIn(6.dp, 150.dp)
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight).page(20.dp),
                    Arrangement.SpaceBetween,
                ) {
                    Column(Modifier.padding(top = spaceAbove, bottom = 16.dp), content = main)
                    aside()
                }
            }
            line()
        }
    }
}

/** A line across the bottom of Today: what it is, what it says, and the page it opens. */
@Composable
fun TodayLine(name: String, value: String, open: () -> Unit) =
    Column(Modifier.fillMaxWidth().page(20.dp)) {
        Hair()
        Tap(
            open,
            Modifier.fillMaxWidth().heightIn(min = 58.dp),
            says = if (value.isEmpty()) name else "$name, $value",
        ) {
            Row(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                if (value.isEmpty()) Label(name, 18, Modifier.weight(1f), weight = Bold)
                else if (stacked) {
                    Column(Modifier.weight(1f)) {
                        Ink(LocalSurface.current.soft) { Label(name, 16) }
                        Label(value, 17, weight = Bold)
                    }
                } else {
                    Ink(LocalSurface.current.soft) { Label(name, 18) }
                    Label(value, 18, Modifier.weight(1f), weight = Bold)
                }
                Chevron()
            }
        }
    }

/** What they signed to wait for, which opens the whole plan. Big news within the hour goes ahead of it. */
@Composable
fun MyPlanLine() {
    val pit = LocalPit.current
    val now = rememberNow()
    val news = Release.close(pit.day, now)
    val isSigned = pit.checkIn(pit.day) != null
    when {
        news != null -> TodayLine("News", newsSaid(news, now)) { pit.open(Page.News) }
        isSigned -> TodayLine("My plan", pit.checkIn.waitingFor ?: "no trade today") { pit.open(Page.Signed(pit.day)) }
        else -> NewsLine()
    }
}

/** For a day without a plan to show. */
@Composable
fun NewsLine() {
    val pit = LocalPit.current
    val now = rememberNow()
    val next = Release.on(pit.day).firstOrNull { it.kind.isBig && it.at > now }
    if (next == null) TodayLine("News and sessions", "") { pit.open(Page.News) }
    else TodayLine("News", newsSaid(next, now)) { pit.open(Page.News) }
}

/** "Jobs report in 23 minutes, at 8:30 AM" */
@Composable
private fun newsSaid(release: Release, now: Instant): String {
    val time = LocalPlatform.current.time(release.at)
    val title = release.kind.title
    return if (release.at > now) "$title in ${wait(now, release.at)}, at $time" else "$title came out at $time"
}

/** Small words on the page itself, with what they are about above them. */
@Composable
fun Aside(heading: String, words: String, open: (() -> Unit)? = null) {
    val face =
        @Composable {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Ink(LocalSurface.current.soft) { Label(heading, 17) }
                    BasicText(words, style = style(18.sp, Medium).copy(lineHeight = 1.25.em))
                }
                if (open != null) Chevron()
            }
        }
    val modifier = Modifier.fillMaxWidth().padding(bottom = 14.dp)
    if (open == null) Box(modifier) { face() } else Tap(open, modifier, says = "$heading. $words") { face() }
}

/** The line they left themselves at the last close. */
@Composable
fun LastNote() {
    val pit = LocalPit.current
    val (day, note) = pit.ledger.noteForToday(pit.day) ?: return
    val heading = if (day == pit.day.previous) "Last session I told myself" else "On ${day.short} I told myself"
    Aside(heading, note)
}

/** The time by the app's clock, looked at again every little while. */
@Composable
fun rememberNow(every: Long = 15_000): Instant {
    var now by remember { mutableStateOf(Clock.now) }
    LaunchedEffect(Unit) {
        while (true) {
            withContext(Dispatchers.Default) { delay(every) }
            now = Clock.now
        }
    }
    return now
}

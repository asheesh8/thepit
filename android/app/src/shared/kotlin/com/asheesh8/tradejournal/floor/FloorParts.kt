package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Short
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.floor

// How the Floor moves, the same as on the iPhone. Nothing grows, shrinks or slides as a whole page. What was tapped
// travels to its new place at the same size, the rest fades in around it, and going back runs the same way in reverse.

/** The top of an open page, with the name of the page before it. */
@Composable
fun FloorTop(more: (() -> Unit)? = null, end: @Composable RowScope.() -> Unit = {}) {
    val floor = LocalPit.current.floor
    val stop = LocalArrival.current.stop
    val before = floor.path.getOrNull(floor.path.indexOfFirst { it === stop } - 1)
    Box(Modifier.settles(0.dp)) {
        BackBar(remember { before?.let { floor.name(it.page) } } ?: LocalBase.current, LocalLeave.current, more, end)
    }
}

/** Who, what kind of thing it is, and when. */
@Composable
fun Byline(name: String, photo: String?, at: Instant, note: String? = null, size: Dp = 40.dp) =
    Row(
        Modifier.fillMaxWidth().heightIn(min = size),
        Arrangement.spacedBy(10.dp),
        if (note == null) Alignment.CenterVertically else Alignment.Top,
    ) {
        Photo(name, photo, size)
        Column(Modifier.weight(1f)) {
            Short(name, 17, weight = Bold)
            if (note != null) Ink(LocalSurface.current.soft) { Short(note, 14) }
        }
        Ink(LocalSurface.current.soft) { Short(onTheFloor(at), 14) }
    }

/** "9:42 AM" today, "Wed" this week, "Dec 28" before that. */
@Composable
fun onTheFloor(at: Instant): String {
    val now = Clock.now.atZone(ZoneId.systemDefault())
    val then = at.atZone(ZoneId.systemDefault())
    if (now.toLocalDate() == then.toLocalDate()) return LocalPlatform.current.time(at)
    return DateTimeFormatter.ofPattern(if (Duration.between(then, now).toDays() < 6) "EEE" else "MMM d", Locale.US)
        .format(then)
}

/** "futures and forex". */
fun List<String>.listed() = if (size < 3) joinToString(" and ") else dropLast(1).joinToString(", ") + ", and " + last()

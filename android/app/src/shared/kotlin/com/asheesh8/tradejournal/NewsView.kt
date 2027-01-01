package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.opens
import com.asheesh8.tradejournal.rules.session

/** Today's sessions on a dial, and the news dates, on the trader's own clock. */
@Composable
fun NewsView() {
    val pit = LocalPit.current
    val day = pit.day
    val now = rememberNow()
    val time = LocalPlatform.current::time
    val today = Release.on(day)
    Screen({ Behind(); Heading("News and sessions") }) {
        Ground {
            Block {
                Box(Modifier.fillMaxWidth().padding(vertical = 6.dp), Alignment.Center) { SessionDial(day, now, today.map { it.at }) }
                Facts(*Session.entries.map { session ->
                    val hours = session.hours(day)
                    Fact(session.title, if (hours == null) "Closed today" else if (now < hours.opens) "at ${time(hours.opens)}" else if (now < hours.closes) "to ${time(hours.closes)}" else "Closed", if (session == Session.asia) 1f else 1.2f)
                }.toTypedArray())
            }
            Block {
                var first = true
                @Composable fun row(left: String, name: String, words: String) { if (!first) Hair(); first = false; NewsRow(left, name, words) }
                for (release in today) row(time(release.at), release.kind.title, release.kind.meaning + if (release.at <= now) " Already out." else "")
                if (today.isEmpty()) row("Today", if (Release.knows(day)) "No big news" else "I don’t know", if (Release.knows(day)) "None of the numbers I know of come out." else "My news dates end before this day.")
                Release.nextBig(day, now)?.let { next ->
                    val on = TradingDay.at(next.at)
                    row(on.short, next.kind.title, "The next big one. ${on.name} at ${time(next.at)}. ${next.kind.meaning}")
                }
            }
            Ink(LocalSurface.current.soft) { Label("News dates come from the US statistics offices and the Federal Reserve, checked January 1, 2027. They can move. Sessions are the stock exchange hours in Tokyo, London and New York. Times are on this phone’s clock.", 15, Modifier.padding(horizontal = 2.dp)) }
        }
    }
}

@Composable
private fun NewsRow(left: String, name: String, words: String) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(horizontal = 14.dp, vertical = 11.dp), Arrangement.spacedBy(10.dp)) {
    Box(Modifier.width(78.dp)) { Short(left, 17, weight = Bold) }
    Column(Modifier.weight(1f)) { Label(name, 18, weight = Bold); Ink(LocalSurface.current.soft) { Typed(words, 16) } }
}

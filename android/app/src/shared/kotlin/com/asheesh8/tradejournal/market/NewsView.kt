package com.asheesh8.tradejournal.market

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
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.today.long
import com.asheesh8.tradejournal.today.rememberNow

/** The day's sessions on one dial, and the next big news. */
@Composable
fun NewsView() {
    val pit = LocalPit.current
    val day = pit.day
    val now = rememberNow()
    val today = Release.on(day)
    val next = today.firstOrNull { it.kind.isBig && it.at > now } ?: Release.nextBig(day, now)
    Screen({
        Behind()
        Heading("News and sessions")
    }) {
        Ground {
            Block {
                Box(Modifier.fillMaxWidth().padding(vertical = 18.dp), Alignment.Center) {
                    SessionDial(day, now, today.filter { it.kind.isBig }.map { it.at })
                }
            }
            Block {
                val words = if (next == null) "I don’t know" else "${next.kind.title}, ${whenItIs(next, day)}"
                Told("Next big news", words, first = true) { pit.open(Page.NewsDates) }
            }
        }
    }
}

@Composable
private fun whenItIs(release: Release, today: TradingDay): String {
    val day = TradingDay.at(release.at)
    return if (day == today) "today at ${LocalPlatform.current.time(release.at)}" else day.long
}

/** When each session opens, everything that comes out today, and where the dates are from. */
@Composable
fun NewsDatesView() {
    val pit = LocalPit.current
    val day = pit.day
    val now = rememberNow()
    val time = LocalPlatform.current::time
    val today = Release.on(day)
    Screen({
        Behind()
        Heading("News and hours")
    }) {
        Ground {
            Block {
                if (today.isEmpty()) NoNews(day)
                today.forEachIndexed { i, release ->
                    if (i > 0) Hair()
                    NewsRow(
                        time(release.at),
                        release.kind.title,
                        release.kind.meaning + if (release.at <= now) " Already out." else "",
                    )
                }
                Release.nextBig(day, now)?.let { next ->
                    val on = TradingDay.at(next.at)
                    Hair()
                    NewsRow(
                        on.short,
                        next.kind.title,
                        "The next big one. ${on.name} at ${time(next.at)}. ${next.kind.meaning}",
                    )
                }
            }
            Block {
                Session.entries.forEachIndexed { i, session ->
                    val hours = session.hours(day)
                    val open = if (hours == null) "closed today" else "${time(hours.opens)} to ${time(hours.closes)}"
                    Detail(session.title, open, first = i == 0, open = null)
                }
            }
            Ink(LocalSurface.current.soft) { Label(SOURCES, 15, Modifier.padding(horizontal = 2.dp)) }
        }
    }
}

private const val SOURCES =
    "News dates come from the US statistics offices and the Federal Reserve, checked January 1, 2027. " +
        "They can move. Sessions are the stock exchange hours in Tokyo, London and New York. " +
        "Times are on this phone’s clock."

@Composable
private fun NoNews(day: TradingDay) =
    if (Release.knows(day)) NewsRow("Today", "No big news", "None of the numbers I know of come out.")
    else NewsRow("Today", "I don’t know", "My news dates end before this day.")

@Composable
private fun NewsRow(left: String, name: String, words: String) =
    Row(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(horizontal = 14.dp, vertical = 11.dp),
        Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.width(78.dp)) { Short(left, 17, weight = Bold) }
        Column(Modifier.weight(1f)) {
            Label(name, 18, weight = Bold)
            Ink(LocalSurface.current.soft) { Typed(words, 16) }
        }
    }

package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Release
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Linked
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Words

private class Habitual(val name: String, val how: String)

private val threeThings =
    listOf(
        Habitual("Check in", "Before I trade. I set what I can lose and what I’m waiting for."),
        Habitual("Log each trade", "Ten seconds. Made or lost, and was it in the plan?"),
        Habitual("Close the day", "One line to myself for next time."),
    )

@Composable
fun Morning(started: Boolean) {
    val pit = LocalPit.current
    val book = pit.ledger.book
    val isFirstDay = !started && pit.store.signed.isEmpty() && book.trades.isEmpty() && book.closings.isEmpty()
    val now = rememberNow()
    val news = if (isFirstDay) null else Release.soon(pit.day, now)
    TodayPage(
        panel = {
            Button(if (started) "Finish checking in" else "Check in", onClick = pit::openCheckIn)
            val day = pit.unclosed
            if (day == null) Gap(6)
            else
                Linked("Close ${if (day == pit.day) "today" else day.name}", Modifier.fillMaxWidth()) {
                    pit.page = Page.Close(day)
                }
        },
        line = { if (news != null) NewsSoonLine(news, now) else if (!isFirstDay) NewsLine() },
        aside = {
            val oneChange = book.weeks.lastOrNull()?.change.orEmpty()
            val hasNote = pit.ledger.noteForToday(pit.day) != null
            when {
                // The line under it has the news, and one sentence is enough.
                news != null -> {}
                hasNote -> LastNote()
                oneChange.isNotEmpty() -> Aside("This week I’m changing one thing", oneChange)
            }
        },
    ) {
        when {
            isFirstDay -> ThreeThings()
            started -> Words(listOf(app("I haven’t"), mine("finished"), app("checking in.")), 62)
            else -> Words(listOf(app("I haven’t"), mine("checked in"), app("yet.")), 62)
        }
    }
}

/** What this app asks of someone who has never used it. */
@Composable
private fun ThreeThings() {
    Words(listOf(app("Three small things,"), mine("every trading day.")), 46, Modifier.padding(bottom = 18.dp))
    for (thing in threeThings) {
        Hair()
        Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 12.dp)) {
            Label(thing.name, 20, weight = Bold)
            Ink(LocalSurface.current.soft) { Typed(thing.how, 17) }
        }
    }
}

@Composable
fun Resting() {
    val pit = LocalPit.current
    TodayPage(
        panel = {
            CloseTheDay()
            Linked("I took a trade anyway", Modifier.fillMaxWidth()) { pit.page = Page.Logging(null) }
        },
        line = { MyPlanLine() },
    ) {
        Words(listOf(app("I’m"), mine("not trading"), app("today.")), 68)
        Words(listOf(app("Sitting out counts as a day I kept my limits.")), 24, Modifier.padding(top = 12.dp))
    }
}

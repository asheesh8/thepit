package com.asheesh8.tradejournal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.Sync
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere. */
private object Links {
    /** Google Play needs a privacy policy link inside the app before it can be tested in public. */
    val privacy: String? = null
    /** Where a trader can write to the app's makers, such as a mailto link. */
    val contact: String? = null
}

@Composable
fun Page(title: String, back: Page?, panel: @Composable () -> Unit = {}, content: @Composable () -> Unit) {
    val pit = LocalPit.current
    val done = { if (back == null) pit.show(Tab.review) else pit.page = back }
    LocalPlatform.current.Back(true, done)
    Screen({ TopBar(title) { Small("Done", onClick = done) } }, { panel() }) { content() }
}

@Composable
fun SettingsView() {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    Page("Settings", null) {
        Scrolling(0) {
            Row("Add a habit question", pit.store.habit?.title?.lowercase() ?: "off") { pit.page = Page.HabitChoice }
            Row("Learn to journal") { pit.page = Page.Learn }
            val sync = pit.sync
            if (sync.server != null) Row("${platform.appName} account", if (sync.isOn) "on" else if (sync.trouble == Sync.Trouble.SignedOut) "signed out" else "off") { pit.page = Page.ThePitAccount }
            if (sync.website.rules.isNotEmpty()) Row("My rules", "${sync.website.rules.size}") { pit.page = Page.Pinned }
            Row("My data", if (sync.isOn) "here and in my account" else "on this phone") { pit.page = Page.About }
            Links.privacy?.let { link -> Row("Privacy policy") { platform.open(link) } }
            Links.contact?.let { link -> Row("Write to ${platform.appName}") { platform.open(link) } }
            Rule()
        }
    }
}

@Composable
private fun Row(label: String, value: String = "", onClick: () -> Unit) = Tap(onClick, Modifier.fillMaxWidth(), says = if (value.isEmpty()) label else "$label, $value") {
    Column {
        Rule()
        Row(Modifier.fillMaxWidth().heightIn(min = 64.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { OneLine(label, 28.dp.fixed) }
            if (value.isNotEmpty()) Label(value, 17, lines = 1)
        }
    }
}

/** One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one. */
@Composable
fun HabitView() {
    val pit = LocalPit.current
    val habit = pit.store.habit
    Page("Habit question", Page.Settings, {
        for (option in listOf(null) + Habit.entries) {
            val chosen = habit == option
            Tap({ pit.store.habit = option }, Modifier.fillMaxWidth().heightIn(min = 54.dp), chosen = chosen) {
                Ends {
                    OneLine(option?.title ?: "Nothing else", 36.dp.fixed, weight = if (chosen) Bold else Regular, tracking = -0.028f)
                    val ink = LocalInk.current
                    if (chosen) Canvas(Modifier.size(22.dp, 18.dp)) {
                        drawLine(ink, Offset(0f, size.height * 0.55f), Offset(size.width * 0.36f, size.height), 3.5.dp.toPx())
                        drawLine(ink, Offset(size.width * 0.33f, size.height), Offset(size.width, 0f), 3.5.dp.toPx())
                    }
                }
            }
        }
        Rule(faint = true, Modifier.padding(top = 8.dp))
    }) {
        Scrolling {
            Words(if (habit == null) listOf(app("When I check in, I’m asked about trading and"), mine("nothing else.")) else listOf(app("When I check in, I’m also asked about"), mine("${habit.title.lowercase()}.")), 56)
            Words(listOf(app("It’s one question with three answers: I already went, I’m going after, not today. There’s no score.")), 25)
        }
    }
}

private class Lesson(val who: String, val what: String, val kind: String, val link: String)

private val lessons = listOf(
    Lesson("PB Trading", "What to write before, during and after a trade.", "19 minute video", "https://www.youtube.com/watch?v=V9TZfY2Okn0"),
    Lesson("Brett Steenbarger", "Five ways journals go wrong.", "Article", "https://traderfeed.blogspot.com/2019/05/trading-psychology-techniques-1-keeping.html"),
    Lesson("Jared Tendler", "Three questions for a blank page.", "Article", "https://jaredtendler.com/effective-journaling"),
    Lesson("ICT", "Marking up a Nasdaq chart, from the month down.", "Video", "https://www.youtube.com/watch?v=FQqwmDJOtxk"),
    Lesson("ICT", "Write every day, even with no trade.", "58 minute video", "https://www.youtube.com/watch?v=QSqIeu9tjek"),
    Lesson("Brett Steenbarger", "Plan for being wrong first.", "Short video", "https://www.youtube.com/watch?v=Zac73JRW4oI"),
    Lesson("Brett Steenbarger", "Turn a grade into tomorrow’s plan.", "Webinar", "https://www.youtube.com/watch?v=nW5EfXCkqKI"),
)

/** People who teach journaling well, and what each one is good for. */
@Composable
fun LearnView() {
    val platform = LocalPlatform.current
    Page("Learn to journal", Page.Settings) {
        Scrolling(0) {
            Words(listOf(app("Start with"), mine("one line a day.")), 62, Modifier.padding(bottom = 22.dp))
            for (lesson in lessons) Tap({ platform.open(lesson.link) }, Modifier.fillMaxWidth(), says = "${lesson.what} ${lesson.who}. ${lesson.kind}. Opens outside the app.") {
                Column(Modifier.padding(bottom = 16.dp), Arrangement.spacedBy(8.dp)) {
                    Rule()
                    Words(listOf(mine(lesson.what)), 28)
                    Label("${lesson.who}. ${lesson.kind}.", 16)
                }
            }
            Rule()
            Label("These open outside the app. ${platform.appName} isn’t connected to any of these people.", 16, Modifier.padding(top = 12.dp))
        }
    }
}

@Serializable private data class Copy(val checkIns: List<CheckIn>, val book: Ledger.Book)
private val readable = Json { prettyPrint = true; encodeDefaults = true; explicitNulls = false }

/** Where the answers live, and how to take them or delete them. */
@Composable
fun AboutView() {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val name = platform.appName
    var erasing by rememberSaveable { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val sync = pit.sync
    if (erasing) {
        platform.Back(true) { erasing = false }
        val where = when {
            sync.isOn -> "from this phone and from my $name account. What I shared or wrote on the website stays there until I delete it there."
            sync.known != null -> "from this phone. I’m signed out, so the copy in my account stays."
            else -> "from this phone. $name has no copy to bring back. An older Google backup of this phone could still have one."
        }
        // The account goes first. If it can't be reached, this phone keeps everything too.
        val erase = { if (!sync.busy || !sync.isOn) pit.work { if (sync.erase()) pit.erase() else { failed = true; erasing = false } } }
        HoldPage(listOf(app("Delete"), mine("every check-in, trade, account and note"), app(where)), 50f, "Hold to delete", "Hold to delete", "Can’t hold? Tap here instead", erase) {
            TopBar("My data") { Small("Cancel") { erasing = false } }
        }
        return
    }
    Page("My data", Page.Settings, {
        Choices(
            "Save a copy" to { platform.saveCopy(readable.encodeToString(Copy.serializer(), Copy(pit.store.signed, pit.ledger.book))) },
            "Delete everything" to { erasing = true },
        )
        Rule(faint = true)
    }) {
        Scrolling {
            if (failed) Words(listOf(mine("Couldn’t reach $name, so nothing was deleted.")), 25)
            if (sync.isOn) Words(listOf(app("What I write is on this phone"), mine("and in my account.")), 62)
            else Words(listOf(app("What I write"), mine("is on this phone.")), 62)
            if (!sync.isOn) Words(listOf(app("My sleep, my mood, my arguments and my trades aren’t sent to $name, and they never reach the feed.")), 25)
            Words(listOf(app("If this phone’s own Google backup is on, it keeps a copy of my entries in my Google account, without the chart pictures. If it’s off, losing this phone loses the journal.")), 25)
            Words(listOf(app("$name is a journal. It places no trades and gives no advice.")), 25)
        }
    }
}

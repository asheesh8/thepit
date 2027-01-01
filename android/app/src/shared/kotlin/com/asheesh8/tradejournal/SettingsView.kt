package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.FloorPerson
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.Hold
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.rules.Sync
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import kotlin.math.floor
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json

/** Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere. */
private object Links {
    /** Google Play needs a privacy policy link inside the app before it can be tested in public. */
    val privacy: String? = null
    /** Where a trader can write to the app's makers, such as a mailto link. */
    val contact: String? = null
}

/** A page of settings: its way back, its name, and blocks. */
@Composable
fun Page(title: String, panel: @Composable ColumnScope.() -> Unit = {}, blocks: @Composable ColumnScope.() -> Unit) = Screen({ Behind(); Heading(title) }, panel) { Ground(content = blocks) }

/** Who I am here. How often I stuck to the plan comes first, and profit isn't on it. */
@Composable
fun MeView() {
    val pit = LocalPit.current
    val floor = pit.floor
    val me = floor.me
    val open = pit.sync.let { floor.home?.isOpen == true }
    LaunchedEffect(open) { if (me == null) floor.enter() }
    // By the Floor when there is one, because that is what others see. By the journal on this phone when there isn't.
    var found by remember { mutableStateOf<FloorPerson?>(null) }
    var following by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(me, floor.top) { if (me != null && floor.top == null) try { found = floor.home?.person(me.id); floor.mark(me.id, again = true); following = floor.home?.following() } catch (stopped: CancellationException) { throw stopped } catch (_: Exception) {} }
    Screen({ Behind { SettingsButton { pit.open(Page.Settings) } } }) {
        Ground {
            val trades = pit.ledger.book.trades
            if (me != null) Block {
                Who(me.name, me.photo, about(me.bio, me.markets))
                found?.let { person ->
                    Hair()
                    if ((person.judged ?: 0) == 0) Ink(LocalSurface.current.soft) { Label("How often I stuck to the plan goes here, once I share trades.", 15, Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) }
                    else Stuck("Stuck to the plan, trades I shared", person.planned ?: 0, person.judged ?: 0, floor.marks[me.id].orEmpty())
                    Facts(Fact("Followers", "${person.followers ?: 0}"), Fact("Following", following?.toString() ?: "…"))
                }
                Hair()
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                    Tap({ floor.open(FloorPage.Edit) }, Modifier.weight(1f), align = Alignment.Center) { Short("Edit my page", 16, weight = Bold) }
                    Upright()
                    Tap({ floor.people[me.id] = me.name; floor.open(FloorPage.Person(me.id)) }, Modifier.weight(1f), align = Alignment.Center) { Short("See it as others do", 16, weight = Bold) }
                }
            } else if (trades.isNotEmpty()) Block { Stuck("Stuck to the plan, every trade I logged", trades.count { it.inPlan }, trades.size, trades.map { it.inPlan }) }
            if (me == null && floor.home != null && !open) Block {
                Words(listOf(mine("I’m not signed in."), app("The journal works without it. The Floor and chats need it.")), 18, Modifier.padding(14.dp))
                Foot("Sign in") { pit.show(Tab.floor) }
            }
            Block { Detail("Learn to journal", first = true) { pit.open(Page.Learn) } }
        }
    }
}

@Composable
private fun Stuck(name: String, kept: Int, all: Int, marks: List<Boolean>) = Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 11.dp, bottom = 14.dp)) {
    Ink(LocalSurface.current.soft) { Label(name, 13) }
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { OneLine("$kept of $all", 38.dp.fixed, tracking = -0.04f) }
        if (!stacked) Marks(marks.takeLast(22), 30.dp, silent = true)
    }
}

@Composable
fun SettingsView() {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val sync = pit.sync
    Page("Settings") {
        Block { Detail("Extra check-in question", pit.store.habit?.title ?: "Off", first = true) { pit.open(Page.HabitChoice) } }
        Block {
            val offered = sync.server != null
            if (offered) Detail("My ${platform.appName} account", if (sync.isOn) "Signed in" else if (sync.trouble == Sync.Trouble.SignedOut) "Signed out" else "Off", first = true) { pit.open(Page.ThePitAccount) }
            if (sync.website.rules.isNotEmpty()) Detail("My rules", "${sync.website.rules.size}", first = !offered) { pit.open(Page.Pinned) }
            Detail("My data", if (sync.isOn) "Here and in my account" else "On this phone", first = !offered && sync.website.rules.isEmpty()) { pit.open(Page.About) }
        }
        if (Links.privacy != null || Links.contact != null) Block {
            Links.privacy?.let { link -> Detail("Privacy", first = true) { platform.open(link) } }
            Links.contact?.let { link -> Detail("Write to ${platform.appName}", first = Links.privacy == null) { platform.open(link) } }
        }
    }
}

/** One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one. */
@Composable
fun HabitView() {
    val pit = LocalPit.current
    val habit = pit.store.habit
    Page("Extra question") {
        Ink(LocalSurface.current.ink) { Typed("When I check in, I can also be asked about one thing outside trading. It has three answers: I already went, I’m going after, not today. There’s no score.", 18, Modifier.padding(horizontal = 2.dp)) }
        Block {
            (listOf(null) + Habit.entries).forEachIndexed { i, option ->
                val chosen = habit == option
                if (i > 0) Hair()
                Tap({ pit.store.habit = option }, Modifier.fillMaxWidth().heightIn(min = 56.dp), chosen = chosen) {
                    Ends(Modifier.padding(horizontal = 14.dp)) { Label(option?.title ?: "Nothing else", 20, weight = if (chosen) Bold else Regular); if (chosen) Check() }
                }
            }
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
    Page("Learn to journal") {
        Words(listOf(app("Start with"), mine("one line a day.")), 34, Modifier.padding(horizontal = 2.dp, vertical = 4.dp))
        Block {
            lessons.forEachIndexed { i, lesson ->
                if (i > 0) Hair()
                Tap({ platform.open(lesson.link) }, Modifier.fillMaxWidth(), says = "${lesson.what} ${lesson.who}. ${lesson.kind}. Opens outside the app.") {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { Typed(lesson.what, 19, weight = Bold); Ink(LocalSurface.current.soft) { Label("${lesson.who}. ${lesson.kind}.", 15) } }
                        Chevron()
                    }
                }
            }
        }
        Ink(LocalSurface.current.soft) { Label("These open outside the app. ${platform.appName} isn’t connected to any of these people.", 15, Modifier.padding(horizontal = 2.dp)) }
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
    Page("My data", {
        Button("Save a copy") { platform.saveCopy(readable.encodeToString(Copy.serializer(), Copy(pit.store.signed, pit.ledger.book))) }
        Linked("Delete everything", Modifier.fillMaxWidth()) { erasing = true }
    }) {
        if (failed) Block(marked = true) { Said("Couldn’t reach $name, so nothing was deleted.") }
        Block {
            Words(listOf(app("What I write is on this phone"), if (sync.isOn) mine("and in my account.") else mine("and nowhere else.")), 25, Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp))
            if (!sync.isOn) { Hair(); Said("My sleep, my mood, my arguments and my trades aren’t sent to $name, and they never reach the feed.") }
            Hair()
            Said("If this phone’s own Google backup is on, it keeps a copy of my entries in my Google account, without the chart pictures. If it’s off, losing this phone loses the journal.")
        }
        Ink(LocalSurface.current.soft) { Label("$name is a journal. It places no trades and gives no advice.", 15, Modifier.padding(horizontal = 2.dp)) }
    }
}

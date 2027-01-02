package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.pitboss.Critique
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.LedgerBook
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.start
import kotlin.math.floor
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json

/** Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere. */
object Links {
    /** Google Play needs a privacy policy link inside the app before it can be tested in public. */
    val privacy: String? = null
    /** Where a trader can write to the app's makers, such as a mailto link. */
    val contact: String? = null
}

/** A page of settings: its way back, its name, and blocks. */
@Composable
fun Page(title: String, panel: @Composable ColumnScope.() -> Unit = {}, blocks: @Composable ColumnScope.() -> Unit) =
    Screen(
        {
            Behind()
            Heading(title)
        },
        panel,
    ) {
        Ground(content = blocks)
    }

@Composable
fun SettingsView() {
    val pit = LocalPit.current
    val sync = pit.sync
    Page("Settings") {
        Block {
            Detail("What can interrupt me", first = true, symbol = Symbol.Bell) { pit.open(Page.Interruptions) }
            val habit = pit.store.habit?.title ?: "Off"
            Detail("Extra check-in question", habit, symbol = Symbol.Dumbbell) { pit.open(Page.HabitChoice) }
            val rules = sync.website.rules
            if (rules.isNotEmpty()) Detail("My rules", "${rules.size}", symbol = Symbol.Plan) { pit.open(Page.Pinned) }
            if (sync.server != null) Detail("Pit Boss", symbol = Symbol.PitBoss) { pit.open(Page.BossSettings) }
        }
        Block {
            Detail("My account and data", first = true, symbol = Symbol.Person) { pit.open(Page.AccountAndData) }
            if (Links.privacy != null || Links.contact != null)
                Detail("Privacy and help", symbol = Symbol.Shield) { pit.open(Page.PrivacyAndHelp) }
            Detail("News and sessions", symbol = Symbol.Clock) { pit.open(Page.News) }
            Detail("Learn to journal", symbol = Symbol.School) { pit.open(Page.Learn) }
            if (pit.floor.service != null)
                Detail("Community Needs", symbol = Symbol.Idea) { pit.open(Page.CommunityNeeds) }
        }
        if (sync.isOn) SignOutBlock()
    }
}

/** No chevron, because it does something instead of opening something. */
@Composable
private fun SignOutBlock() {
    val pit = LocalPit.current
    var isLeaving by remember { mutableStateOf(false) }
    val signOut = {
        isLeaving = true
        pit.work {
            pit.sync.signOut()
            isLeaving = false
        }
    }
    Block {
        Tap(signOut, Modifier.fillMaxWidth().heightIn(min = 52.dp), enabled = !isLeaving) {
            val edges = Modifier.padding(horizontal = 14.dp, vertical = 8.dp)
            Row(edges, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Picture(Symbol.Leave)
                Label("Sign out", 18, weight = Regular)
            }
        }
    }
}

/** One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one. */
@Composable
fun HabitView() {
    val pit = LocalPit.current
    val habit = pit.store.habit
    Page("Extra question") {
        Ink(LocalSurface.current.ink) {
            Typed(
                "When I check in, I can also be asked about one thing outside trading. It has three answers: I already went, I’m going after, not today. There’s no score.",
                18,
                Modifier.padding(horizontal = 2.dp),
            )
        }
        Block {
            (listOf(null) + Habit.entries).forEachIndexed { i, option ->
                val chosen = habit == option
                if (i > 0) Hair()
                Tap({ pit.store.habit = option }, Modifier.fillMaxWidth().heightIn(min = 56.dp), chosen = chosen) {
                    Ends(Modifier.padding(horizontal = 14.dp)) {
                        Label(option?.title ?: "Nothing else", 20, weight = if (chosen) Bold else Regular)
                        if (chosen) Check()
                    }
                }
            }
        }
    }
}

private class Lesson(val who: String, val what: String, val kind: String, val link: String)

private val lessons =
    listOf(
        Lesson(
            "PB Trading",
            "What to write before, during and after a trade.",
            "19 minute video",
            "https://www.youtube.com/watch?v=V9TZfY2Okn0",
        ),
        Lesson(
            "Brett Steenbarger",
            "Five ways journals go wrong.",
            "Article",
            "https://traderfeed.blogspot.com/2019/05/trading-psychology-techniques-1-keeping.html",
        ),
        Lesson(
            "Jared Tendler",
            "Three questions for a blank page.",
            "Article",
            "https://jaredtendler.com/effective-journaling",
        ),
        Lesson(
            "ICT",
            "Marking up a Nasdaq chart, from the month down.",
            "Video",
            "https://www.youtube.com/watch?v=FQqwmDJOtxk",
        ),
        Lesson(
            "ICT",
            "Write every day, even with no trade.",
            "58 minute video",
            "https://www.youtube.com/watch?v=QSqIeu9tjek",
        ),
        Lesson(
            "Brett Steenbarger",
            "Plan for being wrong first.",
            "Short video",
            "https://www.youtube.com/watch?v=Zac73JRW4oI",
        ),
        Lesson(
            "Brett Steenbarger",
            "Turn a grade into tomorrow’s plan.",
            "Webinar",
            "https://www.youtube.com/watch?v=nW5EfXCkqKI",
        ),
    )

/** People who teach journaling well, and what each one is good for. */
@Composable
fun LearnView() {
    val platform = LocalPlatform.current
    Page("Learn to journal") {
        Words(
            listOf(app("Start with"), mine("one line a day.")),
            34,
            Modifier.padding(horizontal = 2.dp, vertical = 4.dp),
        )
        Block {
            lessons.forEachIndexed { i, lesson ->
                if (i > 0) Hair()
                Tap(
                    { platform.open(lesson.link) },
                    Modifier.fillMaxWidth(),
                    says = "${lesson.what} ${lesson.who}. ${lesson.kind}. Opens outside the app.",
                ) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp),
                        Arrangement.spacedBy(10.dp),
                        Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                            Typed(lesson.what, 19, weight = Bold)
                            Ink(LocalSurface.current.soft) { Label("${lesson.who}. ${lesson.kind}.", 15) }
                        }
                        Chevron()
                    }
                }
            }
        }
        Ink(LocalSurface.current.soft) {
            Label(
                "These open outside the app. ${platform.appName} isn’t connected to any of these people.",
                15,
                Modifier.padding(horizontal = 2.dp),
            )
        }
    }
}

@Serializable
private data class Copy(
    val checkIns: List<CheckIn>,
    val whyITrade: String?,
    val book: LedgerBook,
    val strategies: List<Strategy>,
    val tests: List<TestTrade>,
    val writeUps: List<WriteUp>,
    val pitBoss: Map<String, Critique>,
)

private fun writeCopy(pit: Pit): String {
    val playbook = pit.playbook.book
    val copy =
        Copy(
            pit.store.signed,
            pit.store.why,
            pit.ledger.book,
            playbook.strategies,
            playbook.tests,
            playbook.writeUps,
            pit.boss.critiques,
        )
    return readable.encodeToString(Copy.serializer(), copy)
}

private val readable = Json {
    prettyPrint = true
    encodeDefaults = true
    explicitNulls = false
}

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
        val where =
            when {
                sync.isOn ->
                    "from this phone and from my $name account. What I shared or wrote on the website stays there until I delete it there."
                sync.known != null -> "from this phone. I’m signed out, so the copy in my account stays."
                else ->
                    "from this phone. $name has no copy to bring back. An older Google backup of this phone could still have one."
            }
        // The account goes first. If it can't be reached, this phone keeps everything too.
        val erase = {
            if (!sync.busy || !sync.isOn)
                pit.work {
                    if (sync.erase()) pit.erase()
                    else {
                        failed = true
                        erasing = false
                    }
                }
        }
        HoldPage(
            listOf(app("Delete"), mine("every check-in, trade, account, strategy and note"), app(where)),
            50f,
            "Hold to delete",
            "Hold to delete",
            "Can’t hold? Tap here instead",
            erase,
        ) {
            TopBar("My data") { Small("Cancel") { erasing = false } }
        }
        return
    }
    Page(
        "My data",
        {
            Button("Save a copy") { platform.saveCopy(writeCopy(pit)) }
            Linked("Delete everything", Modifier.fillMaxWidth()) { erasing = true }
        },
    ) {
        if (failed) Block(marked = true) { Said("Couldn’t reach $name, so nothing was deleted.") }
        Block {
            Words(
                listOf(
                    app("What I write is on this phone"),
                    if (sync.isOn) mine("and in my account.") else mine("and nowhere else."),
                ),
                25,
                Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp),
            )
            if (pit.boss.hasAgreed) {
                Hair()
                Said(
                    "When I ask Pit Boss, the words it shows me go to $name and to Claude, an AI made by Anthropic. Its answers are only on this phone."
                )
            }
            if (!sync.isOn) {
                Hair()
                Said(
                    "My sleep, my mood, my arguments and my trades aren’t sent to $name, and they never reach the feed."
                )
            }
            Hair()
            Said(
                "If this phone’s own Google backup is on, it keeps a copy of my entries in my Google account, without the chart pictures. If it’s off, losing this phone loses the journal."
            )
        }
        Ink(LocalSurface.current.soft) {
            Label(
                "$name is a journal. It places no trades and gives no advice.",
                15,
                Modifier.padding(horizontal = 2.dp),
            )
        }
    }
}

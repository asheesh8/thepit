package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Asked
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typing
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.ideas
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.question
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Check
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.MoreButton
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Sure
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** The three questions after a run of tests: one thing seen, one thing learned, one thing to carry on with. */
private enum class WriteUpStep(val start: String, val question: String, val ideas: List<String>) {
    Saw(
        "I saw",
        "What kept showing up?",
        listOf(
            "it works best after a sweep",
            "most losers came late in the session",
            "I’d have skipped half of these",
        ),
    ),
    Learned(
        "It taught me",
        "What do I know now that I didn’t?",
        listOf(
            "wait for the close",
            "the first try is the good one",
            "it needs room to the next level",
        ),
    ),
    Next(
        "Next time I’ll",
        "One thing to carry into the next run.",
        listOf(
            "only take it in the first hour",
            "test 20 more before I trade it",
            "write down the ones I skip",
        ),
    ),
}

@Serializable
private data class WriteUpDraft(
    val step: WriteUpStep = WriteUpStep.Saw,
    val texts: Map<WriteUpStep, String> = emptyMap(),
) {
    val text
        get() = texts[step].orEmpty()

    fun type(text: String) = copy(texts = texts + (step to text))

    fun says(step: WriteUpStep) = texts[step].orEmpty().trim()
}

@Composable
fun WriteUpTestsView(id: String) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    var draft by rememberDraft(WriteUpDraft.serializer()) { WriteUpDraft() }
    val step = draft.step
    val count = pit.playbook.listFreshTests(id).size
    val before =
        WriteUpStep.entries
            .filter { it < step && draft.says(it).isNotEmpty() }
            .flatMap { listOf(app(it.start), mine(draft.says(it).ended)) }
    fun next(typed: WriteUpDraft) {
        if (step != WriteUpStep.Next) {
            draft = typed.copy(step = WriteUpStep.entries[step.ordinal + 1])
            return
        }
        pit.playbook.put(typed.finish(id, count, pit.day))
        pit.page = Page.Taught(id)
    }
    Asking(
        left = strategy.name,
        phrases = listOf(app("In"), mine(count.of("test"))) + before + listOf(app(step.start), blank),
        largest = if (step == WriteUpStep.Saw) 76 else 46,
        cancel = pit::back,
        back =
            { draft = draft.copy(step = WriteUpStep.entries[step.ordinal - 1]) }.takeIf {
                step != WriteUpStep.Saw
            },
        at = step.ordinal + 1 to WriteUpStep.entries.size,
    ) {
        Tray(step.question) {
            key(step) { Typing("In my words", draft.text) { draft = draft.type(it) } }
            Ideas(step.ideas, isShown = draft.text.isEmpty()) { draft = draft.type(it) }
            val label = if (step == WriteUpStep.Next) "That’s it" else "Next"
            val skip = { next(draft.type("")) }
            NextOrSkip(label, draft.text.isNotBlank(), skip.takeIf { step != WriteUpStep.Saw }) {
                next(draft)
            }
        }
    }
}

private fun WriteUpDraft.finish(strategy: String, count: Int, day: TradingDay) =
    WriteUp(
        strategy = strategy,
        title = "${count.of("test")}, ${day.short}",
        body = says(WriteUpStep.Saw),
        tests = count,
        lesson = says(WriteUpStep.Learned),
        next = says(WriteUpStep.Next),
    )

// Reading them

private enum class AskedAbout {
    Choosing,
    Removing,
    Sharing,
}

/** What a strategy's tests showed, newest first. */
@Composable
fun TaughtView(id: String) {
    val pit = LocalPit.current
    /** The write-up that something is being done about. */
    var chosen by rememberSaveable { mutableStateOf<String?>(null) }
    var asking by rememberSaveable { mutableStateOf(AskedAbout.Choosing) }
    val writeUps = pit.playbook.listWriteUps(id)
    val about = writeUps.firstOrNull { it.id == chosen }
    val close = { chosen = null }
    BlocksPage(
        "What the tests taught me",
        panel = {
            LocalPlatform.current.Back(about != null, close)
            if (about != null) AboutWriteUp(about, asking, { asking = it }, close)
            else {
                Button("Test it") { pit.open(Page.Testing(id)) }
                Gap(4)
            }
        },
    ) {
        for (writeUp in writeUps) {
            key(writeUp.id) {
                WriteUpBlock(writeUp) {
                    asking = AskedAbout.Choosing
                    chosen = writeUp.id
                }
            }
        }
    }
}

/** What can be done about one write-up. */
@Composable
private fun AboutWriteUp(
    writeUp: WriteUp,
    asking: AskedAbout,
    ask: (AskedAbout) -> Unit,
    close: () -> Unit,
) {
    val pit = LocalPit.current
    val name = LocalPlatform.current.appName
    fun share(isShared: Boolean) {
        pit.playbook.shareWriteUp(writeUp.id, isShared)
        close()
    }
    when (asking) {
        AskedAbout.Choosing -> {
            val stopSharing = "Stop sharing" to { share(false) }
            val startSharing = "Share it" to { ask(AskedAbout.Sharing) }
            val sharing = if (writeUp.shared) stopSharing else startSharing.takeIf { pit.sync.isOn }
            val remove = "Remove it" to { ask(AskedAbout.Removing) }
            Options(*listOfNotNull(sharing, remove).toTypedArray(), close = close)
        }
        AskedAbout.Removing ->
            Sure("Remove this write-up?", "The tests stay.", close) {
                pit.playbook.removeWriteUp(writeUp.id)
                close()
            }
        AskedAbout.Sharing -> {
            val more = "Anyone on $name can read it. The tests themselves stay private."
            Asked("Share this write-up?", more, "Share it", close) { share(true) }
        }
    }
}

/** One write-up. What they said they'd do next can be ticked off. */
@Composable
private fun WriteUpBlock(writeUp: WriteUp, more: () -> Unit) = Block {
    Row(Modifier.padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Ink(LocalSurface.current.soft) {
            Label(
                writeUp.title + if (writeUp.shared) ", shared" else "",
                15,
                Modifier.weight(1f),
                lines = 2,
            )
        }
        MoreButton(more, says = "More about ${writeUp.title}")
    }
    Told("I saw", writeUp.body)
    if (writeUp.lesson.isNotEmpty()) Told("It taught me", writeUp.lesson)
    if (writeUp.next.isNotEmpty()) NextTime(writeUp)
}

@Composable
private fun NextTime(writeUp: WriteUp) {
    val pit = LocalPit.current
    val surface = LocalSurface.current
    val isDone = writeUp.done
    val says = "Next time I’ll ${writeUp.next}, ${if (isDone) "done" else "not done yet"}"
    Hair()
    Tap(
        { pit.playbook.markWriteUp(writeUp.id, isDone = !isDone) },
        Modifier.fillMaxWidth(),
        says = says,
        chosen = isDone,
    ) {
        Row(
            Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
            Arrangement.spacedBy(12.dp),
            Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Ink(surface.soft) { Label(if (isDone) "I did it" else "Next time I’ll", 13) }
                Label(writeUp.next, 19, weight = Bold)
            }
            val fill = if (isDone) surface.ink else Color.Transparent
            Box(
                Modifier.size(28.dp).background(fill).border(1.5.dp, surface.ink),
                Alignment.Center,
            ) {
                if (isDone) Ink(surface.back) { Check() }
            }
        }
    }
}

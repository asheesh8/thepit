package com.asheesh8.tradejournal.checkin

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.profile.lineWithWhy
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Pairs
import com.asheesh8.tradejournal.shared.SentenceView
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.Ticks
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

@Serializable
internal data class Checking(
    val checkIn: CheckIn,
    /** An earlier answer being changed. */
    val editing: Step? = null,
    /** They are going back through the questions, so the next Back goes one further. */
    val walking: Boolean = false,
    val choosingEntry: Boolean = false,
    /** Choosing which answer to change, on the page before signing. */
    val choosing: Boolean = false,
) {
    val step: Step?
        get() = editing ?: checkIn.nextStep
}

/** What the trader can do on the check-in's pages. [draft] is where they are in it. */
internal class CheckInPages(private val pit: Pit, private val feel: HapticFeedback, draft: MutableState<Checking>) {
    var at by draft
    val checkIn
        get() = at.checkIn

    /** The plan of the last day they traded, whose answers are offered first. */
    val previous
        get() = pit.store.previousPlan(checkIn.day)

    /** An answer the app replies to isn't kept until they have read the reply. */
    fun answer(step: Step? = null, set: (CheckIn) -> CheckIn) {
        feel.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        val next = set(checkIn)
        if (step != null && next.needsReply(step)) {
            at = Checking(next, step, at.walking)
            return
        }
        at = Checking(next)
        pit.store.keep(next)
    }

    fun change(step: Step, walking: Boolean = false) {
        // These can hold a reply that has to be read again. What was kept stays kept until there is a new answer.
        val kept = pit.checkIn
        val open =
            when (step) {
                Step.Argument -> kept.copy(argument = null)
                Step.Push -> kept.copy(push = null)
                Step.Body -> kept.copy(body = null)
                else -> kept
            }
        at = Checking(open, step, walking)
    }

    /** Leave, and ask the question again when they come back. */
    fun askLater(undo: (CheckIn) -> CheckIn) {
        pit.store.keep(undo(checkIn))
        leave()
    }

    /** It isn't a question of its own, so the setup's answer stays as it is. */
    fun chooseEntry(minutes: Int) {
        val next = checkIn.copy(entryMinutes = minutes)
        pit.store.keep(next)
        at = at.copy(checkIn = next, choosingEntry = false)
    }

    fun sign() {
        val signed = checkIn.copy(signedAt = Clock.now)
        pit.store.sign(signed)
        at = Checking(signed)
    }

    fun leave() = pit.leaveCheckIn()

    fun goBack() {
        val step = at.step
        val editing = at.editing
        when {
            checkIn.signedAt != null -> leave()
            at.choosingEntry -> at = at.copy(choosingEntry = false)
            at.choosing -> at = at.copy(choosing = false)
            // Back from a reply is the question it answered.
            step != null && checkIn.needsReply(step) -> change(step, at.walking)
            editing != null && !at.walking -> at = Checking(pit.checkIn)
            else -> goToQuestionBefore(step)
        }
    }

    private fun goToQuestionBefore(step: Step?) {
        val before = checkIn.steps.takeWhile { it != step }.lastOrNull()
        if (before == null) leave() else change(before, walking = true)
    }
}

/** The morning's sentence, one question at a time. [note] is the line they left themselves at the last close. */
@Composable
fun CheckInView(note: String?) {
    val pit = LocalPit.current
    val draft = rememberDraft(Checking.serializer()) { Checking(pit.checkIn) }
    val pages = CheckInPages(pit, LocalHapticFeedback.current, draft)
    val step = pages.at.step
    LocalPlatform.current.Back(true, pages::goBack)
    when {
        pages.checkIn.signedAt != null -> Signed(pages.checkIn, pages::leave)
        step != null -> QuestionPage(pages, step, note)
        pages.at.choosing -> ChooseWhatToChange(pages)
        else -> SigningPage(pages)
    }
}

@Composable
private fun SigningPage(pages: CheckInPages) =
    HoldPage(
        pages.checkIn.sentence(paragraphs = true),
        42f,
        "Hold to sign",
        "Sign",
        "Can’t hold? Tap here to sign",
        pages::sign,
        { pages.change(it) },
        alwaysInstead = true,
        above = lineWithWhy(),
    ) {
        TopBar(pages.checkIn.day.name) { Small("Change something") { pages.at = pages.at.copy(choosing = true) } }
    }

@Composable
private fun ChooseWhatToChange(pages: CheckInPages) =
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        val checkIn = pages.checkIn
        TopBar(checkIn.day.name) { Small("Cancel") { pages.at = pages.at.copy(choosing = false) } }
        SentenceView(
            checkIn.sentence(paragraphs = true),
            42f,
            Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
            scrolls = true,
            change = { pages.change(it) },
        )
        Tray("What do you want to change?") {
            Pairs(checkIn.steps) { step, modifier ->
                Answer(step.title, 24, 50, modifier.padding(end = 12.dp)) { pages.change(step) }
            }
        }
    }

/** The sentence so far, and the answers to the open question under it. */
@Composable
private fun QuestionPage(pages: CheckInPages, step: Step, note: String?) =
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        val checkIn = pages.checkIn
        TopBar(checkIn.day.name) { Small("Skip for now", onClick = pages::leave) }
        Ticks(checkIn.steps.indexOf(step) + 1, checkIn.steps.size)
        val isReply = checkIn.needsReply(step)
        SentenceView(
            checkIn.sentence(open = if (isReply) null else step),
            largestWords(step, isReply) * ((LocalWidth.current.value + 48) / 402).coerceIn(1f, 1.12f),
            Modifier.weight(1f)
                .fillMaxWidth()
                .page(20.dp)
                .padding(top = if (LocalScale.current > 0.93f) 10.dp else 0.dp, bottom = 14.dp),
            scrolls = true,
            change = { pages.change(it) },
        )
        if (step == Step.Sleep && !note.isNullOrEmpty())
            Label("You left yourself a note: $note", 18, Modifier.page().padding(bottom = 20.dp), lines = 4)
        when {
            pages.at.choosingEntry -> EntryTray(pages)
            isReply -> ReplyTray(pages, step)
            else -> QuestionTray(pages, step)
        }
    }

/** The sentence grows with every answer, so its words start large. */
private fun largestWords(step: Step, isReply: Boolean) =
    when (step) {
        Step.Sleep -> 124
        Step.Mood -> 90
        Step.Push -> if (isReply) 56 else 76
        Step.Argument -> if (isReply) 45 else 62
        Step.Body -> 50
        Step.Habit,
        Step.Setup -> 46
        else -> 42
    }

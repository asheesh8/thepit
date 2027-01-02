package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Level
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Own
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.question
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.start
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

@Serializable
private data class Checking(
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

/** The morning's sentence, one question at a time. [note] is the line they left themselves at the last close. */
@Composable
fun CheckInView(note: String?) {
    val pit = LocalPit.current
    val feel = LocalHapticFeedback.current
    var at by rememberDraft(Checking.serializer()) { Checking(pit.checkIn) }
    val checkIn = at.checkIn
    val step = at.step
    val previous = pit.store.previousPlan(checkIn.day)

    /** An answer the app replies to isn't kept until they have read the reply. */
    fun answer(step: Step? = null, set: (CheckIn) -> CheckIn) {
        feel.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        val next = set(at.checkIn)
        if (step != null && next.needsReply(step)) {
            at = Checking(next, step, at.walking)
            return
        }
        at = Checking(next)
        pit.store.keep(next)
    }

    fun change(step: Step, walking: Boolean = false) {
        // These can hold a reply that has to be read again. What was kept stays kept until there is a new answer.
        val open =
            pit.checkIn.let { kept ->
                when (step) {
                    Step.Argument -> kept.copy(argument = null)
                    Step.Push -> kept.copy(push = null)
                    Step.Body -> kept.copy(body = null)
                    else -> kept
                }
            }
        at = Checking(open, step, walking)
    }

    /** Leave, and ask the question again when they come back. */
    fun later(undo: (CheckIn) -> CheckIn) {
        pit.store.keep(undo(at.checkIn))
        pit.leaveCheckIn()
    }

    fun sign() {
        val signed = at.checkIn.copy(signedAt = Clock.now)
        pit.store.sign(signed)
        at = Checking(signed)
    }

    LocalPlatform.current.Back(true) {
        val editing = at.editing
        when {
            checkIn.signedAt != null -> pit.leaveCheckIn()
            at.choosingEntry -> at = at.copy(choosingEntry = false)
            at.choosing -> at = at.copy(choosing = false)
            // Back from a reply is the question it answered.
            step != null && checkIn.needsReply(step) -> change(step, at.walking)
            editing != null && !at.walking -> at = Checking(pit.checkIn)
            else -> {
                val before = checkIn.steps.takeWhile { it != step }.lastOrNull()
                if (before == null) pit.leaveCheckIn() else change(before, walking = true)
            }
        }
    }

    if (checkIn.signedAt != null) {
        Signed(checkIn, pit::leaveCheckIn)
        return
    }
    if (step == null && !at.choosing) {
        HoldPage(
            checkIn.sentence(paragraphs = true),
            42f,
            "Hold to sign",
            "Sign",
            "Can’t hold? Tap here to sign",
            ::sign,
            { change(it) },
            alwaysInstead = true,
            above = lineWithWhy(),
        ) {
            TopBar(checkIn.day.name) { Small("Change something") { at = at.copy(choosing = true) } }
        }
        return
    }

    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        if (step == null) {
            TopBar(checkIn.day.name) { Small("Cancel") { at = at.copy(choosing = false) } }
            SentenceView(
                checkIn.sentence(paragraphs = true),
                42f,
                Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
                scrolls = true,
                change = { change(it) },
            )
            Tray("What do you want to change?") {
                Pairs(checkIn.steps) { it, modifier ->
                    Answer(it.title, 24, 50, modifier.padding(end = 12.dp)) { change(it) }
                }
            }
            return@Column
        }
        TopBar(checkIn.day.name) { Small("Skip for now", onClick = pit::leaveCheckIn) }
        Ticks(checkIn.steps.indexOf(step) + 1, checkIn.steps.size)
        val reply = checkIn.needsReply(step)
        val largest =
            when (step) {
                Step.Sleep -> 124
                Step.Mood -> 90
                Step.Push -> if (reply) 56 else 76
                Step.Argument -> if (reply) 45 else 62
                Step.Body -> 50
                Step.Habit,
                Step.Setup -> 46
                else -> 42
            } * ((LocalWidth.current.value + 48) / 402).coerceIn(1f, 1.12f)
        SentenceView(
            checkIn.sentence(open = if (reply) null else step),
            largest,
            Modifier.weight(1f)
                .fillMaxWidth()
                .page(20.dp)
                .padding(top = if (LocalScale.current > 0.93f) 10.dp else 0.dp, bottom = 14.dp),
            scrolls = true,
            change = { change(it) },
        )
        if (step == Step.Sleep && !note.isNullOrEmpty())
            Label("You left yourself a note: $note", 18, Modifier.page().padding(bottom = 20.dp), lines = 4)

        /** "Yesterday's is filled in." */
        fun last(show: Boolean, what: String) =
            if (!show || previous == null) ""
            else if (previous.day.isDayBefore(checkIn.day)) " Yesterday’s is $what." else " Last time’s is $what."
        when {
            at.choosingEntry ->
                Tray("Which chart do you enter off?") {
                    for (minutes in listOf(1, 3, 5, 15)) Answer("$minutes-minute", 33, 58) {
                        val next = checkIn.copy(entryMinutes = minutes)
                        pit.store.keep(next)
                        at = at.copy(checkIn = next, choosingEntry = false)
                    }
                }
            reply && step == Step.Push ->
                Reply(
                    "The loss is already over. The next trade owes you nothing.",
                    "I’ll come back later",
                    { later { it.copy(push = null) } },
                ) {
                    answer { it.copy(keptGoingAfterLoss = true) }
                }
            reply && step == Step.Argument ->
                Reply(
                    "Make it right before you trade. The market will still be here.",
                    "I’ll do that first",
                    { later { it.copy(argument = null) } },
                ) {
                    answer { it.copy(keptGoing = true) }
                }
            reply ->
                Reply(
                    "Sit this one out. There will be another open.",
                    "I’ll sit out today",
                    { answer { it.sitOut() } },
                ) {
                    answer { it.copy(keptGoingAfterBody = true) }
                }
            else ->
                when (step) {
                    Step.Sleep ->
                        Tray("How much did you sleep?") {
                            for (option in Sleep.entries) Answer(option.label, 44, 62) {
                                answer { it.copy(sleep = option) }
                            }
                        }
                    Step.Mood ->
                        Tray("What state are you in right now?") {
                            Pairs(Mood.entries) { option, modifier ->
                                Answer(option.label, 48, 78, modifier) { answer { it.copy(mood = option) } }
                            }
                        }
                    Step.Push ->
                        Tray("Is anything pushing you to trade today?") {
                            for (option in Push.entries) Answer(option.label, 31, 58) {
                                answer(step) { it.answer(option) }
                            }
                        }
                    Step.Argument ->
                        Tray("Have you argued with anyone?") {
                            for (option in Argument.entries) Answer(option.label, 33, 66) {
                                answer(step) { it.answer(option) }
                            }
                        }
                    Step.Body ->
                        Tray("Drinking, smoking or sick?") {
                            for (option in Body.entries) Answer(option.label, 38, 62) {
                                answer(step) { it.answer(option) }
                            }
                        }
                    Step.Habit ->
                        Tray(checkIn.habit!!.question) {
                            for (option in HabitAnswer.entries) Answer(option.label, 38, 66) {
                                answer { it.copy(habitAnswer = option) }
                            }
                        }
                    Step.Room -> RoomTray(pit.store.accounts) { account -> answer { it.answer(account) } }
                    Step.Stop ->
                        StopTray(
                            checkIn.account?.room ?: 0,
                            checkIn.stop ?: previous?.stop,
                            last(previous?.stop != null, "filled in"),
                        ) { stop ->
                            answer { it.copy(stop = stop) }
                        }
                    Step.Setup ->
                        SetupTray(
                            strategies = pit.playbook.listByLastUse(pit.store.signed).map { Own(it.id, it.name) },
                            previous = previous,
                            note = { last(it, "first") },
                            chooseOwn = { own -> answer { it.answer(own) } },
                            chooseSetup = { setup -> answer { it.answer(setup) } },
                        )
                    Step.Level ->
                        Tray("Which level?") {
                            Level.entries.chunked(2).forEach { pair ->
                                Row(Modifier.fillMaxWidth()) {
                                    pair.forEachIndexed { i, option ->
                                        Answer(option.label, 27, 56, Modifier.weight(if (i == 0) 1.15f else 1f)) {
                                            answer { it.copy(level = option) }
                                        }
                                    }
                                }
                            }
                            Gap(8)
                            Choice("Entry off the ${checkIn.entryMinutes}-minute") {
                                at = at.copy(choosingEntry = true)
                            }
                        }
                    Step.Promise ->
                        Tray("What will you do?" + last(previous?.promise != null, "first")) {
                            for (option in Promise.entries.startingWith(previous?.promise)) Answer(
                                option.label,
                                28,
                                62,
                            ) {
                                answer { it.copy(promise = option) }
                            }
                        }
                }
        }
    }
}

fun <T> List<T>.startingWith(first: T?) =
    if (first == null || first !in this) this else listOf(first) + filter { it != first }

/** A setting that is already filled in, and a way to change it. */
@Composable
fun Choice(label: String, onClick: () -> Unit) =
    Tap(onClick, Modifier.fillMaxWidth(), says = "$label. Change") {
        if (stacked) {
            // Both keep the size that was asked for, so they take a line each.
            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                Label(label, 17, weight = Bold)
                Ink(LocalLook.current.soft) { Label("Change", 17, weight = Bold) }
            }
        } else {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Short(label, 17, weight = Bold) }
                Label("Change", 17, weight = Bold, lines = 1)
            }
        }
    }

/** What the app says back. They can always keep going. */
@Composable
private fun Reply(text: String, button: String, action: () -> Unit, keepGoing: () -> Unit) = Tray {
    Statement(text, 50 * maxOf(LocalScale.current, 0.8f))
    Main(button, Modifier.padding(top = 22.dp), onClick = action)
    Plain("Keep going anyway", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = keepGoing)
}

@Composable
private fun Signed(checkIn: CheckIn, done: () -> Unit) {
    val look = LocalLook.current
    Column(Modifier.fillMaxSize().background(look.paper).belowClock()) {
        TopBar("Signed ${checkIn.day.name}, ${LocalPlatform.current.time(checkIn.signedAt!!)}")
        SentenceUnder(
            lineWithWhy(),
            checkIn.sentence(paragraphs = true),
            42f,
            Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(top = 6.dp, bottom = 8.dp + 48.dp),
        )
        // The same height as the panel they held, so nothing moves and the words stay where they were signed.
        On(look.onPanel) {
            Column(
                Modifier.fillMaxWidth()
                    .background(look.panel)
                    .padding(bottom = bottomSpace())
                    .heightIn(min = HOLD_HEIGHT)
            ) {
                Filling(look.panelLine) { 1f }
                Main(
                    if (checkIn.notTrading) "Done" else "Start the day",
                    Modifier.page().padding(top = 9.dp, bottom = 3.dp),
                    onClick = done,
                )
            }
        }
    }
}

// The money

private enum class Room {
    Confirm,
    Edit,
    Pick,
}

@Serializable
private data class RoomDraft(val mode: Room, val name: String, val amount: String, val focusAmount: Boolean = false)

/** Room left: filled in from the last account used, and the trader confirms it. */
@Composable
private fun RoomTray(accounts: List<Account>, done: (Account) -> Unit) {
    val first = accounts.firstOrNull()
    var at by
        rememberDraft(RoomDraft.serializer()) {
            RoomDraft(if (first == null) Room.Edit else Room.Confirm, first?.name ?: "", first?.room?.toString() ?: "")
        }
    val startNew = { at = RoomDraft(Room.Edit, "", "") }
    if (at.mode == Room.Confirm && first != null)
        Tray("Is this the room you have left on ${first.name}?") {
            Huge(first.room.dollars, (124 * LocalScale.current).toInt(), Modifier.padding(bottom = 16.dp))
            Main("Yes, ${first.room.dollars} left") { done(first) }
            Choices(
                "Fix the balance" to { at = at.copy(mode = Room.Edit, amount = "", focusAmount = true) },
                "Other account" to { if (accounts.size > 1) at = at.copy(mode = Room.Pick) else startNew() },
            )
        }
    else if (at.mode == Room.Pick)
        Tray("Which account?") {
            for (account in accounts.drop(1).take(4)) Answer("${account.name}, ${account.room.dollars}", 30, 58) {
                done(account)
            }
            Answer("A new account", 30, 58, onClick = startNew)
        }
    else {
        val name = at.name.trim()
        val room = at.amount.toIntOrNull() ?: 0
        val typed = if (name.isNotEmpty() && room > 0) Account(name, room) else null
        Tray(
            "How many dollars before the account fails?" +
                if (accounts.any { it.name == at.name }) "" else " You’ll set its rules later."
        ) {
            Line(
                "Account name",
                at.name,
                30,
                capitals = KeyboardCapitalization.Words,
                focus = !at.focusAmount,
                next = true,
            ) {
                at = at.copy(name = it)
            }
            Line("Dollars left", at.amount, number = true, focus = at.focusAmount, done = { typed?.let(done) }) {
                at = at.copy(amount = it)
            }
            Main(
                if (typed == null) "Continue" else "${typed.room.dollars} left",
                Modifier.padding(top = 14.dp, bottom = 8.dp),
                typed != null,
            ) {
                typed?.let(done)
            }
        }
    }
}

private const val MOST_TRADES = 20

@Serializable
private data class StopDraft(
    val loss: Int,
    val trades: Int,
    /** They tapped a number to type it. */
    val typing: Boolean = false,
    val lossText: String = "",
    val tradesText: String = "",
    val focusTrades: Boolean = false,
)

/** The day's stop. It can never be more than the room left. */
@Composable
private fun StopTray(room: Int, start: Stop?, note: String, done: (Stop) -> Unit) {
    var at by rememberDraft(StopDraft.serializer()) { StopDraft(minOf(start?.loss ?: 0, room), start?.trades ?: 0) }
    val stop = Stop(at.loss, at.trades)
    val ready = at.loss > 0 && at.trades > 0
    /** The tapped number starts empty, and the other keeps its value. */
    fun type(trades: Boolean) {
        at =
            at.copy(
                typing = true,
                focusTrades = trades,
                lossText = if (!trades || at.loss == 0) "" else "${at.loss}",
                tradesText = if (trades || at.trades == 0) "" else "${at.trades}",
            )
    }
    Tray("Where do you stop today?$note") {
        if (at.typing) {
            Line("Most you can lose", at.lossText, number = true, focus = !at.focusTrades, next = true) {
                at = at.copy(lossText = it, loss = minOf(it.toIntOrNull() ?: 0, room))
            }
            Line(
                "Most trades",
                at.tradesText,
                number = true,
                focus = at.focusTrades,
                done = { if (ready) done(stop) },
            ) {
                at = at.copy(tradesText = it, trades = minOf(it.toIntOrNull() ?: 0, MOST_TRADES))
            }
        } else
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(24.dp)) {
                val width = LocalWidth.current / 2 - 14.dp
                Box(Modifier.weight(1f)) {
                    Counter(at.loss, at.loss.dollars, "most you can lose", 50, 0..room, width, { type(false) }) {
                        at = at.copy(loss = it)
                    }
                }
                Box(Modifier.weight(1f)) {
                    Counter(at.trades, "${at.trades}", "most trades", 1, 0..MOST_TRADES, width, { type(true) }) {
                        at = at.copy(trades = it)
                    }
                }
            }
        Main(if (ready) "Stop at ${stop.label}" else "Continue", Modifier.padding(top = 14.dp, bottom = 8.dp), ready) {
            done(stop)
        }
    }
}

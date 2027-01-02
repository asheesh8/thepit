package com.asheesh8.tradejournal.checkin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.playbook.SetupTray
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Level
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Own
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.question
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Pairs
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Statement
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.stacked

/** The answers to one question of the morning. */
@Composable
internal fun QuestionTray(pages: CheckInPages, step: Step) {
    val checkIn = pages.checkIn
    val previous = pages.previous
    when (step) {
        Step.Sleep ->
            Tray("How much did you sleep?") {
                for (option in Sleep.entries) Answer(option.label, 44, 62) { pages.answer { it.copy(sleep = option) } }
            }
        Step.Mood ->
            Tray("What state are you in right now?") {
                Pairs(Mood.entries) { option, modifier ->
                    Answer(option.label, 48, 78, modifier) { pages.answer { it.copy(mood = option) } }
                }
            }
        Step.Push ->
            Tray("Is anything pushing you to trade today?") {
                for (option in Push.entries) Answer(option.label, 31, 58) { pages.answer(step) { it.answer(option) } }
            }
        Step.Argument ->
            Tray("Have you argued with anyone?") {
                for (option in Argument.entries) Answer(option.label, 33, 66) {
                    pages.answer(step) { it.answer(option) }
                }
            }
        Step.Body ->
            Tray("Drinking, smoking or sick?") {
                for (option in Body.entries) Answer(option.label, 38, 62) { pages.answer(step) { it.answer(option) } }
            }
        Step.Habit ->
            Tray(checkIn.habit!!.question) {
                for (option in HabitAnswer.entries) Answer(option.label, 38, 66) {
                    pages.answer { it.copy(habitAnswer = option) }
                }
            }
        Step.Room -> RoomTray(LocalPit.current.store.accounts) { account -> pages.answer { it.answer(account) } }
        Step.Stop -> {
            val note = sayAboutLast(checkIn, previous?.takeIf { it.stop != null }, "filled in")
            StopTray(checkIn.account?.room ?: 0, checkIn.stop ?: previous?.stop, note) { stop ->
                pages.answer { it.copy(stop = stop) }
            }
        }
        Step.Setup -> ChooseSetup(pages)
        Step.Level -> LevelTray(pages)
        Step.Promise ->
            Tray("What will you do?" + sayAboutLast(checkIn, previous?.takeIf { it.promise != null }, "first")) {
                for (option in Promise.entries.startingWith(previous?.promise)) Answer(option.label, 28, 62) {
                    pages.answer { it.copy(promise = option) }
                }
            }
    }
}

/** "Yesterday's is filled in." Says nothing without a [previous] day. */
private fun sayAboutLast(checkIn: CheckIn, previous: CheckIn?, what: String) =
    when {
        previous == null -> ""
        previous.day.isDayBefore(checkIn.day) -> " Yesterday’s is $what."
        else -> " Last time’s is $what."
    }

@Composable
private fun ChooseSetup(pages: CheckInPages) {
    val pit = LocalPit.current
    SetupTray(
        strategies = pit.playbook.listByLastUse(pit.store.signed).map { Own(it.id, it.name) },
        previous = pages.previous,
        note = { isShown -> sayAboutLast(pages.checkIn, pages.previous?.takeIf { isShown }, "first") },
        chooseOwn = { own -> pages.answer { it.answer(own) } },
        chooseSetup = { setup -> pages.answer { it.answer(setup) } },
    )
}

@Composable
private fun LevelTray(pages: CheckInPages) =
    Tray("Which level?") {
        for (pair in Level.entries.chunked(2)) Row(Modifier.fillMaxWidth()) {
            pair.forEachIndexed { i, option ->
                Answer(option.label, 27, 56, Modifier.weight(if (i == 0) 1.15f else 1f)) {
                    pages.answer { it.copy(level = option) }
                }
            }
        }
        Gap(8)
        Choice("Entry off the ${pages.checkIn.entryMinutes}-minute") {
            pages.at = pages.at.copy(choosingEntry = true)
        }
    }

@Composable
internal fun EntryTray(pages: CheckInPages) =
    Tray("Which chart do you enter off?") {
        for (minutes in listOf(1, 3, 5, 15)) Answer("$minutes-minute", 33, 58) { pages.chooseEntry(minutes) }
    }

/** Some answers get a word back before the next question. */
@Composable
internal fun ReplyTray(pages: CheckInPages, step: Step) =
    when (step) {
        Step.Push ->
            Reply(
                "The loss is already over. The next trade owes you nothing.",
                "I’ll come back later",
                { pages.askLater { it.copy(push = null) } },
            ) {
                pages.answer { it.copy(keptGoingAfterLoss = true) }
            }
        Step.Argument ->
            Reply(
                "Make it right before you trade. The market will still be here.",
                "I’ll do that first",
                { pages.askLater { it.copy(argument = null) } },
            ) {
                pages.answer { it.copy(keptGoing = true) }
            }
        else ->
            Reply(
                "Sit this one out. There will be another open.",
                "I’ll sit out today",
                { pages.answer { it.sitOut() } },
            ) {
                pages.answer { it.copy(keptGoingAfterBody = true) }
            }
    }

/** What the app says back. They can always keep going. */
@Composable
private fun Reply(text: String, button: String, action: () -> Unit, keepGoing: () -> Unit) = Tray {
    Statement(text, 50 * maxOf(LocalScale.current, 0.8f))
    Main(button, Modifier.padding(top = 22.dp), onClick = action)
    Plain("Keep going anyway", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = keepGoing)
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

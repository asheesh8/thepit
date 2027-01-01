package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Waited
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.low
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.outsidePlan
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.rules.waitingFor
import kotlinx.serialization.Serializable

private enum class Turn { goal, traded, waited, kept, hit, balance, note, sign }

@Serializable
private data class Ending(val path: List<Turn>, val closing: Closing, val balance: Int? = null, val digits: String = "", val fixing: Boolean = false) {
    val turn get() = path.last()
    fun go(next: Turn) = copy(path = path + next, fixing = false, closing = if (next == Turn.sign) closing.copy(note = closing.note.trim()) else closing)
    fun back() = if (fixing) copy(fixing = false) else copy(path = path.dropLast(1))
}

/** Closing the day, signed the same way as the morning. */
@Composable
fun CloseView(day: TradingDay) {
    val pit = LocalPit.current
    val trades = pit.ledger.trades(day)
    val count = trades.size
    var at by rememberDraft(Ending.serializer()) {
        val goal = pit.ledger.noteForToday(day)?.second
        Ending(listOf(if (goal != null) Turn.goal else if (count > 0) Turn.kept else Turn.traded),
            Closing(day, traded = count > 0, goalNote = goal, note = pit.ledger.book.reopened?.takeIf { it.day == day }?.note ?: "", count = count))
    }
    val closing = at.closing
    val morning = pit.checkIn(day)
    val waitingFor = morning?.waitingFor
    val account = pit.ledger.book.accounts.firstOrNull { it.name == morning?.account?.name && it.rule != LimitRule.unknown && !it.failed }
    /** What they signed that morning. Signing no trade means none. */
    val limits = if (morning?.notTrading == true) Stop(0, 0) else morning?.stop
    val cancel = { pit.page = Page.Tabs }
    val back = if (at.path.size > 1 || at.fixing) ({ at = at.back() }) else null

    fun sentence(): List<Phrase> {
        // The keyboard takes half the page, so the note is asked for on its own.
        if (at.turn == Turn.note) return listOf(app("Next time,"), if (closing.note.isEmpty()) blank else mine(closing.note))
        var words = listOf<Phrase>()
        closing.goalNote?.let { note ->
            val goal = closing.goal
            if (at.turn == Turn.goal || goal == null) return listOf(app("I told myself:"), mine(note.ended), app("I"), blank)
            words = listOf(app("I told myself"), mine("${note.unended},"), app("and"), mine("${goal.label}."))
        }
        if (at.turn == Turn.traded) return words + app("I") + blank
        if (closing.traded) {
            words = words + if (count > 0) listOf(app("I traded"), mine(count.times), app("and")) else listOf(app("I traded and"))
            if (at.turn == Turn.kept || closing.kept == null) return words + blank
            words = words + closing.result + app("It hit me")
            val hit = closing.hit
            if (at.turn == Turn.hit || hit == null) return words + blank
            words = words + mine("${hit.label}.")
            if (account != null) {
                val typed = at.digits.toIntOrNull()
                if (at.turn == Turn.balance) return words + app("${account.name} closed at") + if (at.fixing && typed != null) mine(typed.balance) else blank
                at.balance?.let { words = words + app("${account.name} closed at") + mine("${it.balance}.") }
            }
        } else {
            words = words + listOf(app("I"), mine("didn’t trade,"), app("and that counts."))
            if (waitingFor != null) {
                val setup = app(waitingFor.replaceFirstChar { it.uppercase() })
                if (at.turn == Turn.waited) return words + setup + blank
                closing.waited?.let { words = words + setup + mine("${it.label}.") }
            }
        }
        return if (closing.note.isEmpty()) words else words + app("Next time,") + mine(closing.note.ended)
    }

    /** Put what was logged next to the question. The answer is still theirs. */
    fun keptQuestion(): String {
        val question = "Did you keep your limits?"
        if (limits == null || count == 0) return question
        val lost = -trades.low
        return question + when {
            limits.trades == 0 -> " You said you wouldn’t trade, and logged ${count.of("trade")}."
            lost > limits.loss -> " You logged ${lost.dollars} lost against a ${limits.loss.dollars} stop."
            Closing.broken(trades, limits) == Limits.pastLoss -> " You reached your ${limits.loss.dollars} stop, then traded again."
            count > limits.trades -> " You logged ${count.of("trade")} against a limit of ${limits.trades}."
            else -> ""
        }
    }

    @Composable fun ask(largest: Int, tray: @Composable () -> Unit) = Asking(day.name, sentence(), largest, cancel, back, tray)
    fun answer(next: Turn, set: (Closing) -> Closing) { at = at.copy(closing = set(closing)).go(next) }

    when (at.turn) {
        Turn.goal -> ask(60) { Tray("How did last session’s note go?") { for (option in Goal.entries) Answer(option.label, 44, 74) { answer(if (count > 0) Turn.kept else Turn.traded) { it.copy(goal = option) } } } }
        Turn.traded -> ask(100) {
            Tray("Did you trade ${if (day == pit.day) "today" else "on ${day.name}"}?") {
                Answer("didn’t trade", 46, 84) { answer(if (waitingFor == null) Turn.note else Turn.waited) { it.copy(traded = false, kept = null, logged = null, hit = null) } }
                Answer("traded, and didn’t log it", 33, 72) { answer(Turn.kept) { it.copy(traded = true, waited = null) } }
            }
        }
        Turn.waited -> ask(66) { Tray("What happened to your setup?") { for (option in Waited.entries) Answer(option.label, 38, 70) { answer(Turn.note) { it.copy(waited = option) } } } }
        Turn.kept -> ask(84) {
            Tray(keptQuestion()) { for (option in Limits.entries) Answer(option.label, 36, 60) { answer(Turn.hit) { it.copy(kept = option, stop = limits, logged = Closing.broken(trades, limits)) } } }
        }
        Turn.hit -> ask(66) {
            Tray("How hard did ${if (day == pit.day) "today" else day.name} hit you?") { for (option in Hit.entries) Answer(option.label, 44, 70) { answer(if (account == null) Turn.note else Turn.balance) { it.copy(hit = option) } } }
        }
        Turn.balance -> if (account == null) LaunchedEffect(Unit) { at = at.go(Turn.note) } else ask(56) {
            if (at.fixing) Tray {
                val typed = at.digits.toIntOrNull()
                Keypad(at.digits, minus = account.start == 0) { at = at.copy(digits = it) }
                Main(if (typed == null) "Where did it close?" else "It closed at ${typed.balance}", Modifier.padding(vertical = 8.dp), typed != null) { at = at.copy(balance = typed).go(Turn.note) }
            } else Tray("Is this where ${account.name} closed?") {
                Huge(account.balance.balance, 110, Modifier.padding(top = 10.dp, bottom = 20.dp))
                Main("Yes, ${account.balance.balance}") { at = at.copy(balance = account.balance).go(Turn.note) }
                Plain("No, fix it") { at = at.copy(digits = "", fixing = true) }
            }
        }
        Turn.note -> ask(50) {
            Tray("One line to yourself for next session. You’ll see it before you check in.") {
                Line("Next time", closing.note, done = { at = at.go(Turn.sign) }) { at = at.copy(closing = closing.copy(note = it)) }
                Main(if (closing.note.isBlank()) "Nothing to add" else "That’s it", Modifier.padding(top = 12.dp)) { at = at.go(Turn.sign) }
                val goal = closing.goalNote
                if (goal != null && closing.note.isEmpty()) Plain("Same as last time", Modifier.fillMaxWidth(), align = Alignment.Center) { answer(Turn.sign) { it.copy(note = goal) } } else Gap(12)
            }
        }
        Turn.sign -> {
            LocalPlatform.current.Back(true) { at = at.back() }
            HoldPage(sentence(), 50f, "Hold to close the day", "Hold to close the day", "Can’t hold? Tap here instead", done = {
                val balance = at.balance
                if (closing.traded && balance != null && account != null) pit.ledger.update(account.id) { it.typeBalance(balance, closed = true) }
                pit.ledger.close(closing.copy(signedAt = Clock.now))
                pit.page = Page.Tabs
            }) {
                TopBar("Back", { at = at.back() }) { Small("Cancel", onClick = cancel) }
            }
        }
    }
}

/** One day: what they said on white, what they did on red. */
@Composable
fun DayView(day: TradingDay) {
    val pit = LocalPit.current
    LocalPlatform.current.Back(true) { pit.page = Page.Tabs }
    Column(Modifier.fillMaxSize().background(Color.White).belowClock()) {
        TopBar("${day.name}, ${day.short}") { Small("Done") { pit.page = Page.Tabs } }
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val tall = maxHeight
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Half("What I said", pit.checkIn(day)?.said ?: listOf(app("I"), mine("didn’t check in.")))
                // Red carries on to the bottom, however short the day was.
                Ink(Color.White) { Half("What I did", did(pit, day), Modifier.background(Red).heightIn(min = tall).padding(bottom = bottomSpace())) }
            }
        }
    }
}

@Composable
private fun Half(title: String, phrases: List<Phrase>, modifier: Modifier = Modifier) =
    Column(modifier.fillMaxWidth().page(20.dp).padding(top = 16.dp, bottom = 26.dp), Arrangement.spacedBy(10.dp)) {
        Label(title, 16, Modifier.semantics { heading() })
        Words(phrases, 38)
    }

private fun did(pit: Pit, day: TradingDay): List<Phrase> {
    val trades = pit.ledger.trades(day)
    val closing = pit.ledger.closing(day) ?: return (if (trades.isEmpty()) emptyList() else listOf(app("I traded"), mine("${trades.size.times}."))) + app("I") + mine("never closed the day.")
    val next = if (closing.note.isEmpty()) emptyList() else listOf(app("Next time,"), mine(closing.note.ended))
    if (!closing.traded) return listOf(app("I"), mine("didn’t trade."), app("That counts.")) + next
    return buildList {
        if (trades.isEmpty()) { add(app("I traded and")); addAll(closing.result) } else {
            addAll(listOf(app("I traded"), mine(trades.size.times), app("and")))
            addAll(closing.result)
            addAll(trades.outsidePlan)
            // What happened to the promise about two losses in a row. Said plainly, kept or not.
            val minutes = pit.ledger.minutesAway(day)
            if (minutes != null) when (pit.checkIn(day)?.promise) {
                Promise.walkAway -> { add(app("After two losses in a row I")); add(mine(if (minutes < 15) "logged another trade ${maxOf(1, minutes).of("minute")} later." else "logged nothing for ${minutes.of("minute")}.")) }
                Promise.stopForDay -> { add(app("After two losses in a row I")); add(mine("kept trading.")) }
                else -> {}
            }
        }
        closing.hit?.let { add(app("It hit me")); add(mine("${it.label}.")) }
        val note = closing.goalNote
        val goal = closing.goal
        if (note != null && goal != null) addAll(listOf(app("I’d told myself"), mine("${note.unended},"), app("and"), mine("${goal.label}.")))
        addAll(next)
    }
}

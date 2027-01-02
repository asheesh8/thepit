package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.Phrase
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
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class Turn {
    Goal,
    Traded,
    Waited,
    Kept,
    Hit,
    Balance,
    Note,
    Sign,
}

@Serializable
private data class Ending(
    val path: List<Turn>,
    val closing: Closing,
    val balance: Int? = null,
    val digits: String = "",
    val fixing: Boolean = false,
) {
    val turn
        get() = path.last()

    fun go(next: Turn) =
        copy(
            path = path + next,
            fixing = false,
            closing = if (next == Turn.Sign) closing.copy(note = closing.note.trim()) else closing,
        )

    fun back() = if (fixing) copy(fixing = false) else copy(path = path.dropLast(1))
}

/** Closing the day, signed the same way as the morning. */
@Composable
fun CloseView(day: TradingDay) {
    val pit = LocalPit.current
    val trades = pit.ledger.trades(day)
    val count = trades.size
    var at by
        rememberDraft(Ending.serializer()) {
            val goal = pit.ledger.noteForToday(day)?.second
            Ending(
                listOf(if (goal != null) Turn.Goal else if (count > 0) Turn.Kept else Turn.Traded),
                Closing(
                    day,
                    traded = count > 0,
                    goalNote = goal,
                    note = pit.ledger.book.reopened?.takeIf { it.day == day }?.note ?: "",
                    count = count,
                ),
            )
        }
    val closing = at.closing
    val morning = pit.checkIn(day)
    val waitingFor = morning?.waitingFor
    val account =
        pit.ledger.book.accounts.firstOrNull {
            it.name == morning?.account?.name && it.rule != LimitRule.Unknown && !it.failed
        }
    /** What they signed that morning. Signing no trade means none. */
    val limits = if (morning?.notTrading == true) Stop(0, 0) else morning?.stop
    val cancel = { pit.page = Page.Tabs }
    val back = if (at.path.size > 1 || at.fixing) ({ at = at.back() }) else null

    fun sentence(): List<Phrase> {
        // The keyboard takes half the page, so the note is asked for on its own.
        if (at.turn == Turn.Note)
            return listOf(app("Next time,"), if (closing.note.isEmpty()) blank else mine(closing.note))
        var words = listOf<Phrase>()
        closing.goalNote?.let { note ->
            val goal = closing.goal
            if (at.turn == Turn.Goal || goal == null)
                return listOf(app("I told myself:"), mine(note.ended), app("I"), blank)
            words = listOf(app("I told myself"), mine("${note.unended},"), app("and"), mine("${goal.label}."))
        }
        if (at.turn == Turn.Traded) return words + app("I") + blank
        if (closing.traded) {
            words =
                words +
                    if (count > 0) listOf(app("I traded"), mine(count.times), app("and"))
                    else listOf(app("I traded and"))
            if (at.turn == Turn.Kept || closing.kept == null) return words + blank
            words = words + closing.result + app("It hit me")
            val hit = closing.hit
            if (at.turn == Turn.Hit || hit == null) return words + blank
            words = words + mine("${hit.label}.")
            if (account != null) {
                val typed = at.digits.toIntOrNull()
                if (at.turn == Turn.Balance)
                    return words +
                        app("${account.name} closed at") +
                        if (at.fixing && typed != null) mine(typed.balance) else blank
                // It was confirmed on that page, so the last reading leaves it out.
            }
        } else {
            words = words + listOf(app("I"), mine("didn’t trade,"), app("and that counts."))
            if (waitingFor != null) {
                val setup = app(waitingFor.replaceFirstChar { it.uppercase() })
                if (at.turn == Turn.Waited) return words + setup + blank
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
        return question +
            when {
                limits.trades == 0 -> " You said you wouldn’t trade, and logged ${count.of("trade")}."
                lost > limits.loss -> " You logged ${lost.dollars} lost against a ${limits.loss.dollars} stop."
                Closing.broken(trades, limits) == Limits.PastLoss ->
                    " You reached your ${limits.loss.dollars} stop, then traded again."
                count > limits.trades -> " You logged ${count.of("trade")} against a limit of ${limits.trades}."
                else -> ""
            }
    }

    /** How many questions there are, by what has been said so far. The last one is signing. */
    val all =
        (if (closing.goalNote != null) 1 else 0) +
            (if (count == 0) 1 else 0) +
            2 +
            if (closing.traded) (if (account == null) 2 else 3) else if (waitingFor == null) 0 else 1
    @Composable
    fun ask(largest: Int, tray: @Composable () -> Unit) =
        Asking(day.name, sentence(), largest, cancel, back, at.path.size to all, tray)
    fun answer(next: Turn, set: (Closing) -> Closing) {
        at = at.copy(closing = set(closing)).go(next)
    }

    when (at.turn) {
        Turn.Goal ->
            ask(60) {
                Tray("How did last session’s note go?") {
                    for (option in Goal.entries) Answer(option.label, 44, 74) {
                        answer(if (count > 0) Turn.Kept else Turn.Traded) { it.copy(goal = option) }
                    }
                }
            }
        Turn.Traded ->
            ask(100) {
                Tray("Did you trade ${if (day == pit.day) "today" else "on ${day.name}"}?") {
                    Answer("didn’t trade", 46, 84) {
                        answer(if (waitingFor == null) Turn.Note else Turn.Waited) {
                            it.copy(traded = false, kept = null, logged = null, hit = null)
                        }
                    }
                    Answer("traded, and didn’t log it", 33, 72) {
                        answer(Turn.Kept) { it.copy(traded = true, waited = null) }
                    }
                }
            }
        Turn.Waited ->
            ask(66) {
                Tray("What happened to your setup?") {
                    for (option in Waited.entries) Answer(option.label, 38, 70) {
                        answer(Turn.Note) { it.copy(waited = option) }
                    }
                }
            }
        Turn.Kept ->
            ask(84) {
                Tray(keptQuestion()) {
                    for (option in Limits.entries) Answer(option.label, 36, 60) {
                        answer(Turn.Hit) {
                            it.copy(kept = option, stop = limits, logged = Closing.broken(trades, limits))
                        }
                    }
                }
            }
        Turn.Hit ->
            ask(66) {
                Tray("How hard did ${if (day == pit.day) "today" else day.name} hit you?") {
                    for (option in Hit.entries) Answer(option.label, 44, 70) {
                        answer(if (account == null) Turn.Note else Turn.Balance) { it.copy(hit = option) }
                    }
                }
            }
        Turn.Balance ->
            if (account == null) LaunchedEffect(Unit) { at = at.go(Turn.Note) }
            else
                ask(56) {
                    if (at.fixing)
                        Tray {
                            val typed = at.digits.toIntOrNull()
                            Keypad(at.digits, minus = account.start == 0) { at = at.copy(digits = it) }
                            Main(
                                if (typed == null) "Where did it close?" else "It closed at ${typed.balance}",
                                Modifier.padding(vertical = 8.dp),
                                typed != null,
                            ) {
                                at = at.copy(balance = typed).go(Turn.Note)
                            }
                        }
                    else
                        Tray("Is this where ${account.name} closed?") {
                            Huge(account.balance.balance, 110, Modifier.padding(top = 10.dp, bottom = 20.dp))
                            Main("Yes, ${account.balance.balance}") {
                                at = at.copy(balance = account.balance).go(Turn.Note)
                            }
                            Plain("No, fix it") { at = at.copy(digits = "", fixing = true) }
                        }
                }
        Turn.Note ->
            ask(50) {
                Tray("One line to yourself for next session. You’ll see it before you check in.") {
                    Line("Next time", closing.note, done = { at = at.go(Turn.Sign) }) {
                        at = at.copy(closing = closing.copy(note = it))
                    }
                    Main(if (closing.note.isBlank()) "Nothing to add" else "That’s it", Modifier.padding(top = 12.dp)) {
                        at = at.go(Turn.Sign)
                    }
                    val goal = closing.goalNote
                    if (goal != null && closing.note.isEmpty())
                        Plain("Same as last time", Modifier.fillMaxWidth(), align = Alignment.Center) {
                            answer(Turn.Sign) { it.copy(note = goal) }
                        }
                    else Gap(12)
                }
            }
        Turn.Sign -> {
            LocalPlatform.current.Back(true) { at = at.back() }
            HoldPage(
                sentence(),
                50f,
                "Hold to close the day",
                "Hold to close the day",
                "Can’t hold? Tap here instead",
                done = {
                    val balance = at.balance
                    if (closing.traded && balance != null && account != null)
                        pit.ledger.update(account.id) { it.typeBalance(balance, closed = true) }
                    pit.ledger.close(closing.copy(signedAt = Clock.now))
                    pit.page = Page.Tabs
                },
            ) {
                TopBar("Back", { at = at.back() }) { Small("Cancel", onClick = cancel) }
            }
        }
    }
}

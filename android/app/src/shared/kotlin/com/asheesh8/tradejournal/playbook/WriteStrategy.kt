package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Typing
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.ideas
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.question
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalInk
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** What is written so far. At step 0 the name is asked for, and after that one line each time. */
@Serializable
private data class Writing(val strategy: Strategy, val step: Int = 0, val text: String = "") {
    val line
        get() = if (step == 0) null else StrategyLine.asked[step - 1]

    val isLast
        get() = step == StrategyLine.asked.size

    /** The same with the typed words in their place. */
    fun keepText(text: String): Writing {
        val line = line ?: return copy(strategy = strategy.copy(name = text.trim()))
        return copy(strategy = strategy.write(line, text))
    }

    fun goTo(next: Int): Writing {
        val words = if (next == 0) strategy.name else strategy.words[StrategyLine.asked[next - 1]].orEmpty()
        return copy(step = next, text = words)
    }

    val sentence: List<Phrase>
        get() {
            val line = line ?: return listOf(app("I call it"), blank)
            // The line before stays, so it is clear where this one goes.
            val before = StrategyLine.asked.take(step - 1).lastOrNull { it in strategy.words }
            val said = before?.let {
                listOf(app(it.start), mine(strategy.words.getValue(it).ended))
            }
            return listOf(mine(strategy.name.ended)) + said.orEmpty() + listOf(app(line.start), blank)
        }
}

/** A name, then six short lines. Every line can be skipped. */
@Composable
fun WriteStrategyView() {
    val pit = LocalPit.current
    var writing by rememberDraft(Writing.serializer()) { Writing(Strategy()) }
    val line = writing.line
    fun next(text: String) {
        val kept = writing.keepText(text)
        if (!writing.isLast) {
            writing = kept.goTo(writing.step + 1)
            return
        }
        pit.playbook.put(kept.strategy.copy(at = Clock.now))
        pit.page = Page.OneStrategy(kept.strategy.id)
    }
    val back = { writing = writing.keepText(writing.text).goTo(writing.step - 1) }
    Asking(
        left = "New strategy",
        phrases = writing.sentence,
        largest = if (line == null) 84 else 50,
        cancel = pit::back,
        back = back.takeIf { line != null },
        at = writing.step + 1 to StrategyLine.asked.size + 1,
    ) {
        Tray(line?.question ?: "A name I’ll know in the morning.") {
            key(writing.step) {
                Typing(if (line == null) "Name" else "In my words", writing.text) {
                    writing = writing.copy(text = it)
                }
            }
            Ideas(line?.ideas.orEmpty(), isShown = writing.text.isEmpty()) {
                writing = writing.copy(text = it)
            }
            val label = if (writing.isLast) "That’s it" else "Next"
            NextOrSkip(
                label,
                writing.text.isNotBlank(),
                skip = { next("") }.takeIf { line != null },
            ) {
                next(writing.text)
            }
        }
    }
}

/** The button under something typed, with a way past it when it can be left out. */
@Composable
fun NextOrSkip(label: String, enabled: Boolean, skip: (() -> Unit)?, next: () -> Unit) =
    Row(
        Modifier.padding(vertical = 12.dp),
        Arrangement.spacedBy(20.dp),
        Alignment.CenterVertically,
    ) {
        Main(label, Modifier.weight(1f), enabled, next)
        if (skip != null) Plain("Skip", onClick = skip)
    }

/** Ready words, so a line can be written with a thumb. */
@Composable
fun Ideas(ideas: List<String>, isShown: Boolean, choose: (String) -> Unit) {
    if (!isShown || ideas.isEmpty()) return
    Row(
        Modifier.fillMaxWidth().padding(top = 10.dp).horizontalScroll(rememberScrollState()),
        Arrangement.spacedBy(8.dp),
    ) {
        for (idea in ideas) Idea(idea) { choose(idea) }
    }
}

@Composable
private fun Idea(idea: String, choose: () -> Unit) =
    Tap(
        choose,
        Modifier.border(1.5.dp, LocalInk.current).padding(horizontal = 12.dp),
        align = Alignment.Center,
    ) {
        // Not Short, which would squeeze the words into the screen instead of letting the row
        // scroll.
        Label(idea, 17, lines = 1)
    }

/** One line of a strategy, or its name when [line] is null. */
@Composable
fun EditStrategyView(id: String, line: StrategyLine?) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    val before = if (line == null) strategy.name else strategy.words[line].orEmpty()
    var text by rememberSaveable { mutableStateOf(before) }
    val takesItOut = line != null && text.isBlank()
    val canKeep = text.isNotBlank() || takesItOut && before.isNotEmpty()
    Asking(strategy.name, listOf(app(line?.start ?: "I call it"), blank), 76, pit::back) {
        Tray(line?.question ?: "Days I already signed keep the old name.") {
            Typing(if (line == null) "Name" else "In my words", text) { text = it }
            Ideas(line?.ideas.orEmpty(), isShown = text.isEmpty()) { text = it }
            Main(
                if (takesItOut && canKeep) "Take the line out" else "Keep it",
                Modifier.padding(vertical = 12.dp),
                canKeep,
            ) {
                pit.playbook.edit(id) {
                    if (line == null) it.copy(name = text.trim()) else it.write(line, text)
                }
                pit.back()
            }
        }
    }
}

/** The lines nobody has written yet. */
@Composable
fun AddLineView(id: String) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    Asking(strategy.name, listOf(mine(strategy.name.ended), blank), 76, pit::back) {
        Tray("Which line do I want to add?") {
            Many(420) {
                for (line in StrategyLine.entries - strategy.written.toSet()) Answer(
                    line.start,
                    30,
                    52,
                ) {
                    pit.page = Page.EditLine(id, line)
                }
            }
        }
    }
}

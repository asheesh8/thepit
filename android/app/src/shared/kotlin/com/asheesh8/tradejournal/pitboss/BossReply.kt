package com.asheesh8.tradejournal.pitboss

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.data.pitboss.Critique
import com.asheesh8.tradejournal.data.pitboss.CritiqueParts
import com.asheesh8.tradejournal.floor.Asked
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.playbook.LeaveMissingPage
import com.asheesh8.tradejournal.playbook.SideNote
import com.asheesh8.tradejournal.settings.PeopleToCall
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Said

private enum class AnswerMenu {
    Reading,
    Choosing,
    Deleting,
}

/** How long one piece of a new answer takes to appear, and how long after the one before it. */
private const val APPEARS_MILLIS = 300
private const val APART_MILLIS = 450

/** What Pit Boss said. */
@Composable
fun BossReply(
    subject: BossSubject,
    critique: Critique,
    /** It came in while this page was open, so its parts arrive one after another. */
    isNew: Boolean,
    hasChanged: Boolean,
    askAgain: () -> Unit,
) {
    val pit = LocalPit.current
    var doing by rememberSaveable { mutableStateOf(AnswerMenu.Reading) }
    val stop = { doing = AnswerMenu.Reading }
    val more = {
        doing = if (doing == AnswerMenu.Reading) AnswerMenu.Choosing else AnswerMenu.Reading
    }
    val parts = critique.parts
    val menu: @Composable ColumnScope.() -> Unit = {
        LocalPlatform.current.Back(true, stop)
        val delete = "Delete this answer" to { doing = AnswerMenu.Deleting }
        val read =
            "What it read" to
                {
                    stop()
                    pit.open(Page.BossDetail(subject, WHAT_IT_READ))
                }
        if (doing == AnswerMenu.Deleting)
            Asked("Delete this answer?", "", "Delete it", stop) {
                pit.back()
                pit.boss.forget(subject)
            }
        else if (parts == null) Options(delete, close = stop) else Options(read, delete, close = stop)
    }
    val openMenu = menu.takeIf { doing != AnswerMenu.Reading }
    if (parts == null) HelpPage(critique, more, openMenu)
    else CritiquePage(subject, parts, isNew, more, openMenu, askAgain.takeIf { hasChanged })
}

/** The advice first. The reasons open, and everything else is under the three squares. */
@Composable
private fun CritiquePage(
    subject: BossSubject,
    parts: CritiqueParts,
    isNew: Boolean,
    more: () -> Unit,
    menu: (@Composable ColumnScope.() -> Unit)?,
    /** Null while the trade or day is still as it was when this was written. */
    askAgain: (() -> Unit)?,
) {
    val pit = LocalPit.current
    val shown = rememberArrival(isNew)
    BossPage(
        parts.verdict,
        note = "Pit Boss",
        size = 50,
        shown = shown(0),
        more = more,
        panel = {
            if (menu != null) menu()
            else if (askAgain != null) {
                Button("Ask again", onClick = askAgain)
                Gap(4)
            }
        },
    ) {
        Block(Modifier.alpha(shown(1))) {
            Ink(LocalSurface.current.soft) {
                Label("Next time", 15, Modifier.padding(start = 14.dp, top = 12.dp))
            }
            Said(parts.nextTime, 22)
        }
        Block(Modifier.alpha(shown(2))) {
            parts.reasons.forEachIndexed { i, (label, _) ->
                Detail(label, first = i == 0) { pit.open(Page.BossDetail(subject, label)) }
            }
        }
        if (askAgain != null) SideNote("I’ve changed this ${subject.kind} since Pit Boss read it.")
        SideNote("An AI wrote this. It can be wrong, and it isn’t financial advice.")
        NotSaved()
    }
}

/**
 * No critique, so no labels and no verdict. The trader may need help, so nothing here waits to appear, and the people
 * to call are the only thing to tap.
 */
@Composable
private fun HelpPage(
    critique: Critique,
    more: () -> Unit,
    menu: (@Composable ColumnScope.() -> Unit)?,
) {
    val (opening, rest) = critique.openingAndRest
    BossPage(opening, size = 28, more = more, panel = { menu?.invoke(this) }) {
        if (rest.isNotEmpty()) Block { Said(rest) }
        PeopleToCall()
        SideNote("Pit Boss is an AI. Nobody at ${LocalPlatform.current.appName} has read this.")
        NotSaved()
    }
}

@Composable
private fun NotSaved() {
    if (LocalPit.current.boss.saveFailed) SideNote("This phone is full, so this answer isn’t saved.")
}

/** How much of each piece shows, from 0 to 1: the verdict, then next time, then the reasons. */
@Composable
private fun rememberArrival(isNew: Boolean): (Int) -> Float {
    val isStill = LocalPlatform.current.still
    val end = 2 * APART_MILLIS + APPEARS_MILLIS
    val passed = remember { Animatable(if (isNew && !isStill) 0f else end.toFloat()) }
    LaunchedEffect(Unit) { passed.animateTo(end.toFloat(), tween(end, easing = LinearEasing)) }
    return { piece -> ((passed.value - piece * APART_MILLIS) / APPEARS_MILLIS).coerceIn(0f, 1f) }
}

private const val WHAT_IT_READ = "What it read"

/** One reason, or the words it was all about. */
@Composable
fun BossDetailView(page: Page.BossDetail) {
    val critique = LocalPit.current.boss.findCritique(page.subject) ?: return LeaveMissingPage()
    val reason = critique.parts?.reasons?.firstOrNull { (label, _) -> label == page.label }
    val text = reason?.second ?: critique.words
    BossPage(page.label) { Block { Said(text, 22) } }
}

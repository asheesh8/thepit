package com.asheesh8.tradejournal.pitboss

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.page

/** A page opened from a trade or a day: its way back, what it is on paper, then blocks. */
@Composable
fun BossPage(
    /** Null when there is nothing to put in a headline. */
    title: String?,
    note: String = "",
    size: Int = 34,
    /** Less than 1 while an answer that just came in is still arriving. */
    shown: Float = 1f,
    more: (() -> Unit)? = null,
    panel: @Composable ColumnScope.() -> Unit = {},
    blocks: @Composable ColumnScope.() -> Unit,
) =
    Screen(
        top = {
            Behind(more)
            if (title != null) BossTitle(title, note, size, shown)
        },
        panel = panel,
    ) {
        Ground(content = blocks)
    }

@Composable
private fun BossTitle(title: String, note: String, size: Int, shown: Float) =
    Column(Modifier.page().padding(top = 2.dp, bottom = 16.dp), Arrangement.spacedBy(6.dp)) {
        if (note.isNotEmpty()) Ink(LocalSurface.current.soft) { Label(note, 15) }
        Words(listOf(mine(title)), size, Modifier.alpha(shown), heading = true)
    }

/** Where the words go. Shown before the trader agrees, and kept in Settings. */
@Composable
fun BossTerms() {
    val appName = LocalPlatform.current.appName
    // The 30 days are Anthropic's promise, not ours. Check its privacy pages again before launch.
    val whoGetsThem =
        "The words go to $appName’s server and on to Claude, an AI made by Anthropic, another company. " +
            "It isn’t told who I am. Anthropic says it deletes them within 30 days, with a few exceptions."
    val whatIsNeverSent =
        "My check-in answers about sleep, mood, arguments and being sober or sick. " +
            "How a day hit me. My accounts and chart pictures."
    Block {
        Told("Who gets my words", whoGetsThem, first = true, weight = Regular)
        Told("What is never sent", whatIsNeverSent, weight = Regular)
        val whoSeesIt = "What it answers stays on this phone. Other traders never see it."
        Told("Who sees the answer", whoSeesIt, weight = Regular)
    }
}

/** Settings: what it is, where words go, and the way out. */
@Composable
fun BossSettingsView() {
    val boss = LocalPit.current.boss
    BossPage(
        if (boss.hasAgreed) "Pit Boss reads only when I ask." else "Pit Boss is off.",
        panel = {
            if (boss.hasAgreed) {
                Button("Turn it off and delete its answers", outlined = true, onClick = boss::erase)
                Gap(4)
            }
        },
    ) {
        if (!boss.hasAgreed) Block { Said("I can ask from any trade or closed day, and agree there first.") }
        BossTerms()
    }
}

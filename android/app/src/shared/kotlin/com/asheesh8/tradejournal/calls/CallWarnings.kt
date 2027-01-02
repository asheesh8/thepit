package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.marked

/** What I should know while I talk. */
@Composable
fun Warnings() {
    val calls = currentCalls()
    Column {
        if (calls.call?.isShowingScreen == true) ScreenWarning(calls::hideScreen)
        calls.problem?.let { Warning(it) }
    }
}

@Composable
private fun ScreenWarning(stop: () -> Unit) =
    Row(
        Modifier.fillMaxWidth().padding(bottom = 12.dp),
        Arrangement.spacedBy(12.dp),
        Alignment.CenterVertically,
    ) {
        Warning("They can see my whole screen. My balance too, if I open it.", Modifier.weight(1f))
        Tap(
            stop,
            Modifier.border(1.dp, LocalLook.current.ink).padding(horizontal = 18.dp),
            says = "Stop showing my screen",
            align = Alignment.Center,
        ) {
            Short("Stop", 17, weight = Bold)
        }
    }

/** A red bar stands beside it, so it isn't missed. */
@Composable
private fun Warning(words: String, modifier: Modifier = Modifier) {
    Label(
        words,
        16,
        modifier.padding(vertical = 8.dp).marked(true).padding(start = 16.dp, top = 2.dp, bottom = 2.dp),
        weight = Bold,
    )
}

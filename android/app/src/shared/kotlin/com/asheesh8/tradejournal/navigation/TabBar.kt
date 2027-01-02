package com.asheesh8.tradejournal.navigation

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Medium
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.newsMark
import com.asheesh8.tradejournal.shared.stacked
import kotlin.math.floor
import kotlinx.coroutines.delay

/** The tabs, at the bottom of the panel: a symbol with its word under it. The open one is filled. */
@Composable
fun TabBar() {
    val pit = LocalPit.current
    val floor = pit.floor
    // Two of them need a server, so without one they aren't offered.
    val tabs = Tab.entries.filter { !it.shared || floor.service != null }
    Row(Modifier.fillMaxWidth()) {
        for (tab in tabs) {
            val isOpen = pit.tab == tab
            val hasNews = tab == Tab.Chats && !isOpen && floor.waiting
            TabButton(tab, isOpen, hasNews, Modifier.weight(1f)) { pit.show(tab) }
        }
    }
}

@Composable
private fun TabButton(tab: Tab, isOpen: Boolean, hasNews: Boolean, modifier: Modifier, open: () -> Unit) {
    val look = LocalLook.current
    // Five words have to fit beside each other, so large text makes them only a little larger.
    val letters = if (stacked) 14.dp else 12.dp
    val says = if (hasNews) "${tab.title}, something new" else tab.title
    val touch = remember { MutableInteractionSource() }
    ShowLargeWhileHeld(tab, touch)
    Tap(open, modifier, says, "tab ${tab.title}", chosen = isOpen, align = Alignment.Center, touch = touch) {
        Ink(if (isOpen) look.panelInk else look.soft) {
            Column(Modifier.padding(vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.newsMark(hasNews, look.panelMark)) { Picture(tab.symbol, 26.dp, isFilled = isOpen) }
                OneLine(tab.title, letters.fixed, weight = if (isOpen) Bold else Medium, tracking = 0f)
            }
        }
    }
}

/** The words under the symbols are small and hardly grow, so a finger that stays on a tab shows it large. */
@Composable
private fun ShowLargeWhileHeld(tab: Tab, touch: InteractionSource) {
    val pit = LocalPit.current
    val isPressed by touch.collectIsPressedAsState()
    LaunchedEffect(isPressed) {
        if (isPressed) {
            delay(LONG_PRESS_MILLIS)
            pit.heldTab = tab
        } else if (pit.heldTab == tab) pit.heldTab = null
    }
    // A page can close under the finger, and then nothing says that it was lifted.
    DisposableEffect(tab) { onDispose { if (pit.heldTab == tab) pit.heldTab = null } }
}

private const val LONG_PRESS_MILLIS = 500L

/** Letting go opens the tab, and sliding off it first does not. */
@Composable
fun LargeTab(tab: Tab, modifier: Modifier) {
    val look = LocalLook.current
    Ink(look.buttonInk) {
        Column(
            modifier.background(look.button).padding(horizontal = 36.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Picture(tab.symbol, 84.dp, isFilled = true)
            Gap(8)
            OneLine(tab.title, 44.dp.fixed, tracking = 0f)
        }
    }
}

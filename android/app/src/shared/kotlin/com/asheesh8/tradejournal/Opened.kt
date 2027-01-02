package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/** A page opened on the Floor: the way back, what it is about, and the panel. */
@Composable
fun Opened(top: @Composable () -> Unit, panel: @Composable () -> Unit, content: @Composable () -> Unit) =
    Column(Modifier.fillMaxSize().belowClock()) {
        top()
        Box(Modifier.fillMaxWidth().weight(1f)) { content() }
        panel()
    }

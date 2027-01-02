package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue

/** A page made of blocks: its way back, its name, and blocks. */
@Composable
fun BlocksPage(
    title: String,
    panel: @Composable ColumnScope.() -> Unit = {},
    blocks: @Composable ColumnScope.() -> Unit,
) =
    Screen(
        {
            Behind()
            Heading(title)
        },
        panel,
    ) {
        Ground(content = blocks)
    }

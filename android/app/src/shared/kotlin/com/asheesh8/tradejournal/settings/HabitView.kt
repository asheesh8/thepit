package com.asheesh8.tradejournal.settings

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Check
import com.asheesh8.tradejournal.shared.Ends
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Tap

/** One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one. */
@Composable
fun HabitView() {
    val pit = LocalPit.current
    val habit = pit.store.habit
    BlocksPage("Extra question") {
        Ink(LocalSurface.current.ink) {
            Typed(
                "When I check in, I can also be asked about one thing outside trading. It has three answers: I already went, I’m going after, not today. There’s no score.",
                18,
                Modifier.padding(horizontal = 2.dp),
            )
        }
        Block {
            (listOf(null) + Habit.entries).forEachIndexed { i, option ->
                val chosen = habit == option
                if (i > 0) Hair()
                Tap({ pit.store.habit = option }, Modifier.fillMaxWidth().heightIn(min = 56.dp), chosen = chosen) {
                    Ends(Modifier.padding(horizontal = 14.dp)) {
                        Label(option?.title ?: "Nothing else", 20, weight = if (chosen) Bold else Regular)
                        if (chosen) Check()
                    }
                }
            }
        }
    }
}

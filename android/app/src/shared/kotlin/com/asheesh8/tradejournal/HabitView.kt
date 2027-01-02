package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Habit

/** One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one. */
@Composable
fun HabitView() {
    val pit = LocalPit.current
    val habit = pit.store.habit
    Page("Extra question") {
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

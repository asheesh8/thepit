package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.Callout
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Tray
import kotlin.math.floor

/** Calling a trade out is finishing a sentence. */
@Composable
fun CallOutPage(trade: String, name: String) {
    val pit = LocalPit.current
    val leave = LocalLeave.current
    var what by rememberSaveable { mutableStateOf<Callout?>(null) }
    var because by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    val chosen = what
    val phrases =
        listOf(app("$name, I call this")) +
            if (chosen == null) listOf(blank)
            else listOfNotNull(mine("${chosen.label}."), because.trim().takeIf { it.isNotEmpty() }?.let(::mine))
    Box(Modifier.settles(0.dp)) {
        Asking("", phrases, if (chosen == null) 76 else 60, leave, if (chosen == null) null else ({ what = null })) {
            if (chosen == null)
                Tray("About the trade, not the trader.") {
                    for (option in Callout.entries) Answer(option.label, 31, 47) { what = option }
                }
            else
                Tray("Say why, if you want to.") {
                    Typing("Because", because, 300) { because = it }
                    Button(
                        if (because.isBlank()) "Leave it at that" else "Say it",
                        Modifier.padding(vertical = 12.dp),
                        enabled = !working,
                    ) {
                        working = true
                        pit.work {
                            if (pit.floor.attempt { pit.floor.service?.callOut(trade, chosen, because.trim()) }) leave()
                            working = false
                        }
                    }
                }
        }
    }
}

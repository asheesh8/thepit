package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.playbook.Explained
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.blockEdge

/** How many strategies someone shares, on their page. Without an answer the row isn't there. */
@Composable
fun StrategiesOfPerson(id: String, name: String) {
    val pit = LocalPit.current
    var count by remember(id) { mutableStateOf(0) }
    LaunchedEffect(id) { count = pit.sync.findStrategiesSharedBy(id)?.size ?: 0 }
    if (count == 0) return
    Block(Modifier.padding(horizontal = blockEdge)) {
        Detail("Strategies", "$count shared", first = true) {
            pit.open(Page.PersonStrategies(id, name))
        }
    }
}

/** The strategies one person shares. Each opens the page where it can be read and copied. */
@Composable
fun PersonStrategiesView(id: String, name: String) {
    val pit = LocalPit.current
    var found by remember { mutableStateOf<List<SharedStrategy>?>(null) }
    var hasFailed by remember { mutableStateOf(false) }
    LaunchedEffect(id) {
        found = pit.sync.findStrategiesSharedBy(id)
        hasFailed = found == null
    }
    BlocksPage("$name’s strategies") {
        val strategies = found.orEmpty()
        when {
            hasFailed ->
                Explained(
                    "I can’t reach ${LocalPlatform.current.appName}",
                    "Try again in a moment.",
                )
            strategies.isNotEmpty() ->
                Block {
                    strategies.forEachIndexed { i, shared ->
                        Detail(shared.strategy.name, first = i == 0) {
                            pit.open(Page.SharedStrategy(shared.strategy.id))
                        }
                    }
                }
            found != null -> Explained("Nothing shared any more", "$name stopped sharing.")
        }
    }
}

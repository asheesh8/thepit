package com.asheesh8.tradejournal.playbook

import androidx.compose.runtime.Composable
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Tray

/** Says which of their strategies a trade was of. */
@Composable
fun LinkTradeView(id: String) {
    val pit = LocalPit.current
    fun link(strategy: String?) {
        pit.ledger.linkTrade(id, strategy)
        pit.back()
    }
    Asking("", listOf(app("This trade was"), blank), 84, pit::back) {
        Tray("Which of my strategies was it?") {
            Many(340) {
                for (strategy in pit.playbook.listByLastUse(pit.store.signed)) Answer(
                    strategy.name,
                    32,
                    58,
                ) {
                    link(strategy.id)
                }
            }
            Answer("none of them", 32, 58) { link(null) }
        }
    }
}

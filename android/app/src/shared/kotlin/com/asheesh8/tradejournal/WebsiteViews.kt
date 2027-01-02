package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.unended

/** Read here, changed there. */
@Composable
fun WebsiteTradeView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val entry = pit.sync.website.trades(besides = pit.ledger.book.trades).firstOrNull { it.id == id }
    if (entry == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    Screen({ Behind() }) {
        Ground {
            Block {
                Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 16.dp)) {
                    Ends {
                        Short(entry.what.unended, 17, weight = Bold)
                        Ink(LocalSurface.current.soft) { Short("${entry.day.name}, ${platform.time(entry.at)}", 15) }
                    }
                    Huge(entry.amount, 84, Modifier.padding(top = 20.dp), LocalWidth.current - 4.dp)
                }
                if (entry.reflection.isNotEmpty()) {
                    Hair()
                    Said(entry.reflection)
                }
            }
            Ink(LocalSurface.current.soft) {
                Label(
                    "Written on the website, so it’s changed there. It doesn’t count toward my stop or my patterns here.",
                    16,
                    Modifier.padding(horizontal = 2.dp),
                )
            }
        }
    }
}

/** The rules pinned on the website. */
@Composable
fun PinnedView() =
    Page("My rules") {
        Block {
            LocalPit.current.sync.website.rules.forEachIndexed { i, rule ->
                if (i > 0) Hair()
                Said(rule.body, 20)
            }
        }
        Ink(LocalSurface.current.soft) {
            Label("Pinned on the website, and changed there.", 16, Modifier.padding(horizontal = 2.dp))
        }
    }

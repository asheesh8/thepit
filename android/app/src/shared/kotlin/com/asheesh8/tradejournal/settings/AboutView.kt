package com.asheesh8.tradejournal.settings

import androidx.compose.foundation.layout.fillMaxWidth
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
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.pitboss.Critique
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.LedgerBook
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Linked
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Words
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json

@Serializable
private data class Copy(
    val checkIns: List<CheckIn>,
    val whyITrade: String?,
    val book: LedgerBook,
    val strategies: List<Strategy>,
    val tests: List<TestTrade>,
    val writeUps: List<WriteUp>,
    val pitBoss: Map<String, Critique>,
)

private fun writeCopy(pit: Pit): String {
    val playbook = pit.playbook.book
    val copy =
        Copy(
            pit.store.signed,
            pit.store.why,
            pit.ledger.book,
            playbook.strategies,
            playbook.tests,
            playbook.writeUps,
            pit.boss.critiques,
        )
    return readable.encodeToString(Copy.serializer(), copy)
}

private val readable = Json {
    prettyPrint = true
    encodeDefaults = true
    explicitNulls = false
}

/** Where the answers live, and how to take them or delete them. */
@Composable
fun AboutView() {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val name = platform.appName
    var erasing by rememberSaveable { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val sync = pit.sync
    if (erasing) {
        platform.Back(true) { erasing = false }
        val where =
            when {
                sync.isOn ->
                    "from this phone and from my $name account. What I shared or wrote on the website stays there until I delete it there."
                sync.known != null -> "from this phone. I’m signed out, so the copy in my account stays."
                else ->
                    "from this phone. $name has no copy to bring back. An older Google backup of this phone could still have one."
            }
        // The account goes first. If it can't be reached, this phone keeps everything too.
        val erase = {
            if (!sync.busy || !sync.isOn)
                pit.work {
                    if (sync.erase()) pit.erase()
                    else {
                        failed = true
                        erasing = false
                    }
                }
        }
        HoldPage(
            listOf(app("Delete"), mine("every check-in, trade, account, strategy and note"), app(where)),
            50f,
            "Hold to delete",
            "Hold to delete",
            "Can’t hold? Tap here instead",
            erase,
        ) {
            TopBar("My data") { Small("Cancel") { erasing = false } }
        }
        return
    }
    BlocksPage(
        "My data",
        {
            Button("Save a copy") { platform.saveCopy(writeCopy(pit)) }
            Linked("Delete everything", Modifier.fillMaxWidth()) { erasing = true }
        },
    ) {
        if (failed) Block(marked = true) { Said("Couldn’t reach $name, so nothing was deleted.") }
        Block {
            Words(
                listOf(
                    app("What I write is on this phone"),
                    if (sync.isOn) mine("and in my account.") else mine("and nowhere else."),
                ),
                25,
                Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp),
            )
            if (pit.boss.hasAgreed) {
                Hair()
                Said(
                    "When I ask Pit Boss, the words it shows me go to $name and to Claude, an AI made by Anthropic. Its answers are only on this phone."
                )
            }
            if (!sync.isOn) {
                Hair()
                Said(
                    "My sleep, my mood, my arguments and my trades aren’t sent to $name, and they never reach the feed."
                )
            }
            Hair()
            Said(
                "If this phone’s own Google backup is on, it keeps a copy of my entries in my Google account, without the chart pictures. If it’s off, losing this phone loses the journal."
            )
        }
        Ink(LocalSurface.current.soft) {
            Label(
                "$name is a journal. It places no trades and gives no advice.",
                15,
                Modifier.padding(horizontal = 2.dp),
            )
        }
    }
}

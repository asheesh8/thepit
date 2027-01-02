package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.navigation.JournalPart
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Foot
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.blockEdge

/** What I shared, the way it stands in the feed. */
@Composable
fun MyPostsPage() {
    val pit = LocalPit.current
    val floor = pit.floor
    var refs by remember { mutableStateOf<List<FloorItem.Ref>?>(null) }
    val isInFront = floor.top == FloorPage.MyPosts
    LaunchedEffect(isInFront) {
        val me = floor.me
        if (isInFront && me != null)
            floor.attempt {
                val items = floor.service?.feed(of = me.id).orEmpty()
                floor.keep(items)
                refs = items.map { it.ref }
            }
    }
    val top: @Composable () -> Unit = {
        Column {
            FloorTop()
            Box(Modifier.settles(0.dp)) { Heading("My posts") }
        }
    }
    Opened(top, { FloorTray() }) {
        LazyColumn(
            Modifier.fillMaxSize().settles().background(LocalLook.current.ground),
            contentPadding = PaddingValues(top = 12.dp, bottom = 20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (refs?.isEmpty() == true) item { ShareFromMyLog { pit.openMyTrades() } }
            items(refs.orEmpty(), { "${it.kind} ${it.id}" }) { ref ->
                floor.items[ref]?.let { FloorRow(it) }
            }
        }
    }
}

@Composable
private fun ShareFromMyLog(open: () -> Unit) =
    Block(Modifier.padding(horizontal = blockEdge)) {
        Said("I haven’t shared anything yet.")
        Foot("Share one from my log", open)
    }

private fun Pit.openMyTrades() {
    part = JournalPart.Trades
    show(Tab.Journal)
}

package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.FeatureRequest
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine

/**
 * Community Needs: what traders asked the app to do, and what became of it. It needs the Floor's
 * account and rules.
 */
@Composable
fun CommunityNeedsView() {
    val pit = LocalPit.current
    val headline = listOf(app("What traders here"), mine("asked the app to do."))
    val top: @Composable () -> Unit = {
        Column {
            Behind()
            Heading("Community Needs")
        }
    }
    FloorGate(top, headline, leave = pit::back) { CommunityNeedsPage(top) }
}

@Composable
private fun CommunityNeedsPage(top: @Composable () -> Unit) {
    val floor = LocalPit.current.floor
    val needs = floor.communityNeeds
    val isInFront = floor.top == null
    // Again each time the trader comes back to this page, because they may have changed something.
    LaunchedEffect(isInFront) { if (isInFront) floor.attempt { needs.load() } }
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        top()
        Segments(NeedsSection.entries.map { it.title }, needs.section.ordinal, size = 20) {
            needs.openSection(NeedsSection.entries[it])
        }
        Hair()
        Box(Modifier.fillMaxWidth().weight(1f)) {
            Pulled(
                { floor.attempt { needs.load() } },
                Modifier.background(LocalLook.current.ground),
            ) {
                // A new list for each section, so that each starts at its top.
                key(needs.section) {
                    needs.requestsInSection?.let { RequestList(it, needs.section) }
                }
            }
        }
        FloorTray { Go("Ask for something") { floor.open(FloorPage.AskForFeature) } }
    }
}

@Composable
private fun RequestList(requests: List<FeatureRequest>, section: NeedsSection) =
    LazyColumn(
        Modifier.fillMaxSize().liesUnderCallPicture(),
        contentPadding = PaddingValues(top = 12.dp, bottom = 12.dp + spaceUnderCallPicture),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (requests.isEmpty())
            item { Words(wordsForNothing(section), 40, Modifier.page(20.dp).padding(top = 4.dp)) }
        items(requests, { it.id }) { FeatureRequestRow(it) }
    }

private fun wordsForNothing(section: NeedsSection): List<Phrase> =
    when (section) {
        NeedsSection.Wanted -> listOf(app("Nobody has asked for"), mine("anything yet."))
        NeedsSection.Built -> listOf(app("Nothing here is"), mine("built yet."))
        NeedsSection.NotNow -> listOf(app("Nothing was"), mine("turned down."))
    }

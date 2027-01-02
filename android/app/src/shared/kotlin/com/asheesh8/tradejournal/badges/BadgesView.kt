package com.asheesh8.tradejournal.badges

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Badge
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.countBadges
import com.asheesh8.tradejournal.rules.highestEarned
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.next
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.stacked

/** The next badge, and the ones already earned. The rest are one tap away, so that the page stays short. */
@Composable
fun BadgesView() {
    val badges = countBadges(LocalPit.current.ledger.book)
    val next = badges.next
    val rest = badges.filter { !it.isEarned && it != next }
    var isShowingTheRest by rememberSaveable { mutableStateOf(false) }
    if (isShowingTheRest) {
        MoreToEarn(rest) { isShowingTheRest = false }
        return
    }
    BlocksPage("Badges") {
        if (next != null) ProgressBlock(next, "Next one")
        EarnedBadges(badges.highestEarned)
        if (rest.isNotEmpty()) Block { Detail("${rest.size} more to earn", first = true) { isShowingTheRest = true } }
    }
}

@Composable
private fun MoreToEarn(badges: List<Badge>, back: () -> Unit) {
    LocalPlatform.current.Back(true, back)
    val top: @Composable () -> Unit = {
        Column {
            BackBar("Badges", back)
            Heading("More to earn")
        }
    }
    // Its own scrolling, so that it starts at its top.
    Screen(top) { key("rest") { Ground { for (badge in badges) ProgressBlock(badge) } } }
}

/** One that isn't earned yet, with a bar for how far along it is. */
@Composable
private fun ProgressBlock(badge: Badge, title: String? = null) = Block {
    val name = "${badge.kind.goal} ${badge.kind.words}"
    // Read as one thing, in the order it stands there.
    val says = listOfNotNull(title, name, "${badge.count} so far").joinToString(". ")
    Column(
        Modifier.padding(horizontal = 14.dp, vertical = 16.dp).clearAndSetSemantics {
            contentDescription = says
        }
    ) {
        if (title != null) Ink(LocalSurface.current.soft) { Label(title, 15, Modifier.padding(bottom = 4.dp)) }
        Words(listOf(mine("${badge.kind.goal}"), app(badge.kind.words)), 26)
        ProgressBar(badge.progress)
        Ink(LocalSurface.current.soft) {
            Label("${badge.count} so far", 15, Modifier.padding(top = 8.dp))
        }
    }
}

@Composable
private fun ProgressBar(progress: Float) {
    val surface = LocalSurface.current
    Box(Modifier.padding(top = 14.dp).fillMaxWidth().height(6.dp).background(surface.line)) {
        Box(Modifier.fillMaxWidth(progress).fillMaxHeight().background(surface.ink))
    }
}

/** Two side by side, equally tall. With large text, one to a line. */
@Composable
private fun EarnedBadges(badges: List<Badge>) {
    val columns = if (stacked) 1 else 2
    for (row in badges.chunked(columns)) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(12.dp)) {
            for (badge in row) EarnedBadge(badge, Modifier.weight(1f).fillMaxHeight())
            // The last one alone keeps to its own half.
            if (row.size < columns) Box(Modifier.weight(1f))
        }
    }
}

@Composable
private fun EarnedBadge(badge: Badge, modifier: Modifier) =
    On(LocalLook.current.onCard) {
        val surface = LocalSurface.current
        val says = "${badge.kind.goal} ${badge.kind.words}. Earned ${badge.earnedOn?.short.orEmpty()}."
        Column(
            modifier
                .heightIn(min = 138.dp)
                .background(surface.back)
                .border(1.dp, surface.line)
                .padding(horizontal = 14.dp, vertical = 12.dp)
                .clearAndSetSemantics { contentDescription = says },
            Arrangement.spacedBy(6.dp),
        ) {
            OneLine("${badge.kind.goal}", 46.dp.fixed)
            Label(badge.kind.words, 17, weight = Regular)
        }
    }

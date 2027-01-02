package com.asheesh8.tradejournal.communityneeds

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FeatureRequest
import com.asheesh8.tradejournal.data.floor.RequestStatus
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Upright
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.fixed

/** One request in the list. The box at the left counts votes, and a tap there adds mine. The rest opens it. */
@Composable
fun FeatureRequestRow(request: FeatureRequest) {
    val floor = LocalPit.current.floor
    Block(Modifier.padding(horizontal = blockEdge)) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            VoteBox(request)
            Upright()
            Tap(
                { floor.open(FloorPage.Request(request.id)) },
                Modifier.weight(1f).heightIn(min = 68.dp),
            ) {
                Column(
                    Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                    Arrangement.spacedBy(5.dp),
                ) {
                    Typed(request.title, 19, weight = Bold)
                    Ink(LocalSurface.current.soft) { Label(askedBy(request, floor.me?.id), 15) }
                }
            }
        }
    }
}

/** Nothing about where it stands while it only waits, because most of them do. */
private fun askedBy(request: FeatureRequest, me: String?): String {
    val who = if (request.authorId == me) "I asked" else "${request.shownAuthor} asked"
    return if (request.status == RequestStatus.Waiting) who else "$who · ${request.status.label}"
}

/** How many want it. It fills in once I do. */
@Composable
private fun VoteBox(request: FeatureRequest) {
    val pit = LocalPit.current
    if (!request.status.acceptsVotes) {
        val says = "${request.voteCount} wanted it"
        Box(
            Modifier.width(VOTE_WIDTH).fillMaxHeight().semantics { contentDescription = says },
            Alignment.Center,
        ) {
            VoteCount(request.voteCount, "wanted it", LocalSurface.current.ink)
        }
        return
    }
    val surface = LocalSurface.current
    val pace = tween<Float>(if (LocalPlatform.current.still) 0 else 300)
    val filled by animateFloatAsState(if (request.hasMyVote) 1f else 0f, pace)
    Tap(
        { pit.toggleVote(request) },
        Modifier.width(VOTE_WIDTH).fillMaxHeight(),
        says = request.voteLabel,
        chosen = request.hasMyVote,
        align = Alignment.Center,
    ) {
        VoteCount(request.voteCount, "Me too", surface.ink)
        FilledTo({ filled }, surface.ink) { VoteCount(request.voteCount, "Me too", surface.back) }
    }
}

private val VOTE_WIDTH = 76.dp

/** The same again in the other color, seen only as far up as it is filled. */
@Composable
private fun BoxScope.FilledTo(amount: () -> Float, paper: Color, content: @Composable () -> Unit) {
    val upTo = Modifier.drawWithContent {
        clipRect(top = size.height * (1 - amount())) { this@drawWithContent.drawContent() }
    }
    Box(Modifier.matchParentSize().then(upTo).background(paper), Alignment.Center) { content() }
}

@Composable
private fun VoteCount(count: Int, label: String, ink: Color) =
    Ink(ink) {
        Column(
            Modifier.padding(horizontal = 6.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            OneLine("$count", 24.dp.fixed, tracking = -0.02f)
            Short(label, 13, weight = Bold)
        }
    }

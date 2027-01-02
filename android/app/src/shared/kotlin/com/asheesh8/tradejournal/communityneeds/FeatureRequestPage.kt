package com.asheesh8.tradejournal.communityneeds

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FeatureRequest
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.floor.RequestStatus
import com.asheesh8.tradejournal.floor.Byline
import com.asheesh8.tradejournal.floor.FillButton
import com.asheesh8.tradejournal.floor.Floor
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.FloorTop
import com.asheesh8.tradejournal.floor.FloorTray
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.LocalLeave
import com.asheesh8.tradejournal.floor.Opened
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.floor.settles
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalInk
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words

/** What the panel of a request asks, once its three squares were tapped. */
private enum class RequestMenu {
    Closed,
    Actions,
    Status,
    TakeDown,
}

/** One request on a page of its own: who asked and when, why it would help, and where it stands. */
@Composable
fun FeatureRequestPage(id: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val needs = floor.communityNeeds
    val leave = LocalLeave.current
    val request = needs.findRequest(id)
    var menu by rememberSaveable { mutableStateOf(RequestMenu.Closed) }
    /** The page is on its way out, so it shouldn't say that the request is gone. */
    var isTakingDown by remember { mutableStateOf(false) }
    val isInFront = floor.top == FloorPage.Request(id)
    LaunchedEffect(isInFront) { if (isInFront) floor.attempt { needs.load() } }
    LocalPlatform.current.Back(menu != RequestMenu.Closed) { menu = RequestMenu.Closed }
    val takeDown = {
        isTakingDown = true
        menu = RequestMenu.Closed
        pit.work { if (floor.attempt { needs.takeDown(id) }) leave() else isTakingDown = false }
    }
    Opened(
        { FloorTop(request?.let { { menu = RequestMenu.Actions } }) },
        { FloorTray { if (request != null) RequestPanel(request, menu, { menu = it }, takeDown) } },
    ) {
        Ground(Modifier.settles()) {
            if (request != null) RequestCard(request)
            else if (needs.requests != null && !isTakingDown)
                Words(
                    listOf(app("This"), mine("isn’t here"), app("any more.")),
                    40,
                    Modifier.padding(12.dp),
                )
        }
    }
}

// The panel

@Composable
private fun ColumnScope.RequestPanel(
    request: FeatureRequest,
    menu: RequestMenu,
    open: (RequestMenu) -> Unit,
    takeDown: () -> Unit,
) {
    val pit = LocalPit.current
    val close = { open(RequestMenu.Closed) }
    when (menu) {
        RequestMenu.Closed -> VoteButton(request)
        RequestMenu.Actions -> Options(*actionsFor(request, pit.floor, open), close = close)
        RequestMenu.Status -> {
            val statuses =
                RequestStatus.entries.map { status ->
                    status.label to
                        {
                            close()
                            pit.work {
                                pit.floor.attempt {
                                    pit.floor.communityNeeds.setStatus(status, request.id)
                                }
                            }
                        }
                }
            Options(*statuses.toTypedArray(), close = close)
        }
        RequestMenu.TakeDown -> {
            Label("Everyone’s “me too” goes with it.", 16, Modifier.padding(bottom = 8.dp))
            Options("Take it down" to takeDown, close = close)
        }
    }
}

private fun actionsFor(
    request: FeatureRequest,
    floor: Floor,
    open: (RequestMenu) -> Unit,
): Array<Pair<String, () -> Unit>> {
    val isOwner = floor.communityNeeds.isOwner
    val canTakeDown = isOwner || request.authorId == floor.me?.id
    val report = {
        open(RequestMenu.Closed)
        floor.open(FloorPage.Report(Reported("need", request.id, request.authorId, request.shownAuthor)))
    }
    val last = if (canTakeDown) "Take it down" to { open(RequestMenu.TakeDown) } else "Report" to report
    return if (isOwner) arrayOf("Change its status" to { open(RequestMenu.Status) }, last) else arrayOf(last)
}

/** The same vote as in the list, as the page's one big button. */
@Composable
private fun VoteButton(request: FeatureRequest) {
    val pit = LocalPit.current
    if (!request.status.acceptsVotes) {
        Label(
            "${request.voteCount} wanted it",
            17,
            Modifier.padding(vertical = 12.dp),
            weight = Bold,
        )
        return
    }
    FillButton(
        request.voteLabel,
        request.hasMyVote,
        Modifier.fillMaxWidth().padding(bottom = 10.dp),
        size = 21,
        height = 58.dp,
        wide = true,
    ) {
        pit.toggleVote(request)
    }
}

// The page

@Composable
private fun RequestCard(request: FeatureRequest) {
    val floor = LocalPit.current.floor
    Block {
        Tap(
            {
                floor.people[request.authorId] = request.shownAuthor
                floor.open(FloorPage.Person(request.authorId))
            },
            Modifier.fillMaxWidth(),
        ) {
            Box(Modifier.padding(horizontal = 14.dp, vertical = 11.dp)) {
                Byline(request.shownAuthor, null, request.askedAt, "Asked for this")
            }
        }
        Column(
            Modifier.padding(start = 14.dp, end = 14.dp, bottom = 14.dp),
            Arrangement.spacedBy(10.dp),
        ) {
            Typed(request.title, 26, weight = Bold)
            if (request.reason.isNotEmpty()) Typed(request.reason, 18)
        }
        Hair()
        StatusLine(request.status)
    }
}

/** Where it stands. The small square fills up as it gets closer. */
@Composable
private fun StatusLine(status: RequestStatus) {
    val progress =
        when (status) {
            RequestStatus.Waiting,
            RequestStatus.NotNow -> 0f
            RequestStatus.Planned -> 0.35f
            RequestStatus.Building -> 0.65f
            RequestStatus.Built -> 1f
        }
    val ink = LocalInk.current
    val filling = Modifier.drawBehind {
        drawRect(
            ink,
            Offset(0f, size.height * (1 - progress)),
            Size(size.width, size.height * progress),
        )
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 46.dp).padding(horizontal = 14.dp),
        Arrangement.spacedBy(8.dp),
        Alignment.CenterVertically,
    ) {
        Box(Modifier.size(16.dp).then(filling).border(1.5.dp, ink))
        Short(status.label, 16, weight = Bold)
    }
}

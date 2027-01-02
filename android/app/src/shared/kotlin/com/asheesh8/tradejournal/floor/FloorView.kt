package com.asheesh8.tradejournal.floor

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.SharedNotesPage
import com.asheesh8.tradejournal.communityneeds.AskForFeaturePage
import com.asheesh8.tradejournal.communityneeds.FeatureRequestPage
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.profile.AddResourceLinkPage
import com.asheesh8.tradejournal.profile.ResourceLinksPage
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page
import kotlin.math.floor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The Floor and the chats, with pages that open on top so the trader's place in them is kept. */
@Composable
fun FloorView(chats: Boolean) {
    val pit = LocalPit.current
    val title = if (chats) "Chats" else "Floor"
    val headline =
        if (chats) listOf(app("Write to traders"), mine("I follow who follow me back."))
        else listOf(app("The Floor is where traders"), mine("say what really happened."))
    FloorGate({ TitleBar(title) }, headline, leave = { pit.show(Tab.Today) }) { if (chats) ChatsPage() else FeedPage() }
}

/** Shows [base], and over it whatever was opened from there. */
@Composable
fun Over(base: @Composable () -> Unit) {
    val floor = LocalPit.current.floor
    val path = floor.path
    val top = path.lastOrNull { !it.leaving }
    // Pages underneath stay as they were, but nothing on them can be touched or read out.
    Box(Modifier.fillMaxSize().then(if (top == null) Modifier else Modifier.clearAndSetSemantics {})) { base() }
    for (stop in path) key(stop.id) {
        Box(
            Modifier.fillMaxSize()
                .then(if (stop.leaving) Modifier else Modifier.pointerInput(Unit) {})
                .then(if (stop == top) Modifier else Modifier.clearAndSetSemantics {})
        ) {
            Arriving(stop) {
                when (val page = stop.page) {
                    is FloorPage.Item -> ItemPage(page.ref)
                    is FloorPage.CallOut -> CallOutPage(page.trade, page.name)
                    is FloorPage.Person -> PersonPage(page.id)
                    FloorPage.People -> PeoplePage()
                    FloorPage.Edit -> EditMyPage()
                    FloorPage.MyPosts -> MyPostsPage()
                    is FloorPage.Chat -> ChatView(page.id)
                    is FloorPage.SharedNotes -> SharedNotesPage(page.chat)
                    FloorPage.NewChat -> NewChatPage()
                    FloorPage.Write -> WritePage(stop)
                    is FloorPage.Share -> SharePage(page.trade)
                    is FloorPage.Report -> ReportPage(page.what)
                    is FloorPage.Request -> FeatureRequestPage(page.id)
                    FloorPage.AskForFeature -> AskForFeaturePage()
                    is FloorPage.ResourceLinks -> ResourceLinksPage(page.person, page.name)
                    FloorPage.AddResourceLink -> AddResourceLinkPage()
                }
            }
        }
    }
}

/** Something didn't work. It comes down from the top, says so, and goes. */
@Composable
fun Trouble() {
    val floor = LocalPit.current.floor
    val still = LocalPlatform.current.still
    val problem = floor.problem
    var said by remember { mutableStateOf("") }
    if (problem != null) said = problem
    LaunchedEffect(problem) {
        if (problem != null) {
            withContext(Dispatchers.Default) { delay(5000) }
            floor.problem = null
        }
    }
    AnimatedVisibility(
        problem != null,
        enter = if (still) fadeIn() else slideInVertically(tween(400, easing = Settle)) { -it },
        exit = if (still) fadeOut() else slideOutVertically(tween(300)) { -it },
    ) {
        On(LocalLook.current.onPanel) {
            Column(Modifier.background(LocalSurface.current.back).belowClock()) {
                Tap(
                    { floor.problem = null },
                    Modifier.fillMaxWidth().page().padding(vertical = 14.dp).semantics {
                        liveRegion = LiveRegionMode.Assertive
                    },
                ) {
                    Label(said, 18, weight = Bold)
                }
                Hair()
            }
        }
    }
}

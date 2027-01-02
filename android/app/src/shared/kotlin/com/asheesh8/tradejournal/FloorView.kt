package com.asheesh8.tradejournal

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.start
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

/**
 * Shows [page] to a trader who is signed in and has signed the Floor's rules, and the way to both to anyone else.
 * [headline] says what is behind it.
 */
@Composable
fun FloorGate(top: @Composable () -> Unit, headline: List<Phrase>, leave: () -> Unit, page: @Composable () -> Unit) {
    val pit = LocalPit.current
    val floor = pit.floor
    // Asked through the journal, which says when someone signs in or out.
    val isOpen = pit.sync.let { floor.service?.isOpen == true }
    var isSigningIn by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(isOpen) {
        if (isOpen) isSigningIn = false
        floor.enter()
    }
    Box(Modifier.fillMaxSize()) {
        val me = floor.me
        when {
            !isOpen && isSigningIn -> SignInView { isSigningIn = false }
            !isOpen -> Door(top, headline) { isSigningIn = true }
            me == null -> Waiting(top)
            me.signed < Floor.RULES -> RulesPage(leave)
            else -> Over(page)
        }
        Trouble()
    }
}

/** What everyone signs once before they can read or write. */
@Composable
private fun RulesPage(leave: () -> Unit) {
    val pit = LocalPit.current
    val rules =
        listOf(
            app("On the Floor I talk about"),
            mine("the trade, not the trader."),
            app("No threats, no hate, no harassment, nothing sexual, no selling."),
            app("If I do it anyway,"),
            mine("it comes down and I’m out."),
        )
    val sign = { pit.work { pit.floor.sign() } }
    HoldPage(rules, 76f, "Hold to sign", "Sign", "Can’t hold? Tap here to sign", sign) {
        TopBar("The Floor") { Small("Cancel", onClick = leave) }
    }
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

/** Before signing in. */
@Composable
private fun Door(top: @Composable () -> Unit, headline: List<Phrase>, signIn: () -> Unit) =
    Screen(top, { Button("Sign in", onClick = signIn) }) {
        val name = LocalPlatform.current.appName
        val needs = "It needs my $name account, the same one as the website. My journal works without it."
        val copy = "Signing in also keeps a copy of my journal in that account."
        Scrolling(22) {
            Words(headline, 50)
            Words(listOf(app(needs)), 22)
            Words(listOf(app(copy), mine("Nobody on the Floor sees a trade until I share it.")), 22)
        }
    }

@Composable
private fun Waiting(top: @Composable () -> Unit) {
    val pit = LocalPit.current
    Screen(top) {
        Ground {
            if (pit.floor.away)
                Block {
                    val edges = Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp)
                    Words(listOf(mine("I can’t reach the Floor."), app("My journal still works.")), 18, edges)
                    Foot("Try again") { pit.work { pit.floor.enter() } }
                }
        }
    }
}

// The feed

@Composable
private fun FeedPage() {
    val floor = LocalPit.current.floor
    val look = LocalLook.current
    val still = LocalPlatform.current.still
    /** Reading, further down: "Say something" is folded into a small button, so there is more room to read. */
    var folded by remember(floor.scope) { mutableStateOf(false) }
    LaunchedEffect(floor.scope) { floor.load(floor.scope) }
    Column(Modifier.fillMaxSize().background(look.paper).belowClock()) {
        TitleBar("Floor") {
            Tap({ floor.open(FloorPage.People) }, says = "Find someone", align = Alignment.Center) {
                Picture(Symbol.Find)
            }
        }
        Segments(Floor.Scope.entries.map { it.name }, floor.scope.ordinal) { floor.scope = Floor.Scope.entries[it] }
        Hair()
        // The feed goes on behind the panel and never changes its own size, so no post moves when the panel does.
        Box(Modifier.fillMaxWidth().weight(1f)) {
            Crossfade(floor.scope, animationSpec = tween(if (still) 0 else 220)) { scope ->
                Feed(scope) { folded = it }
            }
            Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth()) {
                val quick = if (still) 0 else 320
                AnimatedVisibility(
                    folded,
                    Modifier.align(Alignment.End),
                    enter = fadeIn(tween(quick)),
                    exit = fadeOut(tween(quick / 2)),
                ) {
                    Tap(
                        { floor.open(FloorPage.Write) },
                        Modifier.padding(end = blockEdge, bottom = 12.dp),
                        says = "Say something",
                        tag = "say",
                        align = Alignment.Center,
                    ) {
                        Box(Modifier.size(54.dp).background(look.button), Alignment.Center) {
                            Ink(look.buttonInk) { Plus() }
                        }
                    }
                }
                FloorTray(snug = folded, grows = false) {
                    AnimatedVisibility(
                        !folded,
                        enter = fadeIn(tween(quick)) + expandVertically(tween(quick, easing = Settle)),
                        exit = fadeOut(tween(quick / 2)) + shrinkVertically(tween(quick, easing = Settle)),
                    ) {
                        Column { Go("Say something") { floor.open(FloorPage.Write) } }
                    }
                }
            }
        }
    }
}

/** Room under a list for the panel that lies over it. */
val underPanel
    @Composable get() = PaddingValues(top = 12.dp, bottom = 150.dp + bottomSpace() + spaceUnderCallPicture)

@Composable
private fun Feed(scope: Floor.Scope, fold: (Boolean) -> Unit) {
    val floor = LocalPit.current.floor
    val refs = floor.lists[scope]
    val list = rememberLazyListState()
    val density = LocalDensity.current
    val folding =
        remember(list) {
            object : NestedScrollConnection {
                /** How far it has gone since it last turned around. A finger that only wavers changes nothing. */
                private var way = 0f

                override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                    val by = -consumed.y / density.density
                    if (by * way < 0) way = 0f
                    way += by
                    if (list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset < 24 * density.density) {
                        way = 0f
                        fold(false)
                    } else if (way > 40) fold(true) else if (way < -60) fold(false)
                    return Offset.Zero
                }
            }
        }
    val still = LocalPlatform.current.still
    val arrived = floor.arrived
    LaunchedEffect(arrived) {
        if (arrived != floor.shown) {
            floor.shown = arrived
            fold(false)
            if (still) list.scrollToItem(0) else list.animateScrollToItem(0)
        }
    }
    val nearEnd by
        remember(list) {
            derivedStateOf {
                list.layoutInfo.run {
                    totalItemsCount > 0 && (visibleItemsInfo.lastOrNull()?.index ?: 0) >= totalItemsCount - 3
                }
            }
        }
    LaunchedEffect(nearEnd, refs?.size) { if (nearEnd && !refs.isNullOrEmpty()) floor.load(scope, more = true) }
    Pulled({ floor.load(scope) }, Modifier.background(LocalLook.current.ground).nestedScroll(folding)) {
        if (refs != null && refs.isEmpty() && scope == Floor.Scope.Following) NobodyYet()
        else
            LazyColumn(Modifier.fillMaxSize(), list, underPanel, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (refs != null && refs.isEmpty())
                    item {
                        Block(Modifier.padding(horizontal = blockEdge)) {
                            Words(listOf(mine("It’s quiet."), app("Go first.")), 18, Modifier.padding(14.dp))
                        }
                    }
                items(refs.orEmpty(), { "${it.kind} ${it.id}" }) { ref -> floor.items[ref]?.let { FloorRow(it) } }
            }
    }
}

/** A list that loads again when it is pulled down past its top. A line fills across the top, and nothing else moves. */
@Composable
fun Pulled(load: suspend () -> Unit, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val pit = LocalPit.current
    val far = with(LocalDensity.current) { 90.dp.toPx() }
    var pull by remember { mutableStateOf(0f) }
    var loading by remember { mutableStateOf(false) }
    val ink = LocalLook.current.ink
    val pulling = remember {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                if (pull <= 0 || available.y >= 0) return Offset.Zero
                val back = maxOf(-pull, available.y)
                pull += back
                return Offset(0f, back)
            }

            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                if (source != NestedScrollSource.Drag || available.y <= 0 || loading) return Offset.Zero
                pull += available.y / 2
                return Offset(0f, available.y)
            }

            override suspend fun onPreFling(available: Velocity): Velocity {
                if (pull >= far && !loading) {
                    loading = true
                    pit.work {
                        try {
                            load()
                        } finally {
                            loading = false
                            pull = 0f
                        }
                    }
                } else if (!loading) pull = 0f
                return Velocity.Zero
            }
        }
    }
    Box(modifier.fillMaxSize().nestedScroll(pulling)) {
        content()
        Box(
            Modifier.fillMaxWidth().height(4.dp).drawBehind {
                if (pull > 0) drawRect(ink, size = Size(size.width * (pull / far).coerceAtMost(1f), size.height))
            }
        )
    }
}

/** Following, before there is anything in it: a few people to start with, right here. */
@Composable
private fun NobodyYet() {
    val pit = LocalPit.current
    val floor = pit.floor
    var people by remember { mutableStateOf<List<FloorPerson>?>(null) }
    /** This trader follows people already, and they haven't said anything. */
    var some by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        floor.attempt {
            val all = floor.service?.people().orEmpty()
            some = all.any { it.following }
            people = all.filter { !it.following }.take(6)
        }
    }
    val few = people ?: return
    Ground {
        Block {
            Words(
                if (some) listOf(mine("Nobody I follow has said anything yet."), app("Here are more people."))
                else listOf(mine("I don’t follow anyone yet."), app("Here are a few people to start with.")),
                18,
                Modifier.padding(14.dp),
            )
            if (few.any { it.following })
                Foot("See what they’ve said") { pit.work { floor.load(Floor.Scope.Following) } }
        }
        if (few.isNotEmpty())
            Block {
                few.forEachIndexed { i, person ->
                    PersonLine(person, i == 0, if (person.following) "Following" else "Follow", person.following) {
                        pit.work { floor.follow(person) { change -> people = people?.let(change) } }
                    }
                }
            }
        Gap(150)
    }
}

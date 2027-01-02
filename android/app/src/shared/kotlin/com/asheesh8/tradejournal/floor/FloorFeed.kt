package com.asheesh8.tradejournal.floor

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Foot
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Plus
import com.asheesh8.tradejournal.shared.Segments
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.bottomSpace
import kotlin.math.floor

@Composable
fun FeedPage() {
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
private val underPanel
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

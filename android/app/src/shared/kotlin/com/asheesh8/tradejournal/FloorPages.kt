package com.asheesh8.tradejournal

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.Callout
import com.asheesh8.tradejournal.rules.FloorItem
import com.asheesh8.tradejournal.rules.FloorReply
import com.asheesh8.tradejournal.rules.FloorThread
import com.asheesh8.tradejournal.rules.ReportReason
import com.asheesh8.tradejournal.rules.Reported
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.said
import kotlin.math.floor
import kotlin.math.sqrt

/** A page opened on the Floor: the way back, what it is about, and the panel. */
@Composable
fun Opened(top: @Composable () -> Unit, panel: @Composable () -> Unit, content: @Composable () -> Unit) =
    Column(Modifier.fillMaxSize().belowClock()) {
        top()
        Box(Modifier.fillMaxWidth().weight(1f)) { content() }
        panel()
    }

/** What comes while the page is already open moves up into its place. */
@Composable
fun Modifier.comes(by: Dp, moves: Boolean): Modifier {
    val still = LocalPlatform.current.still
    val at = remember { Animatable(if (moves) 0f else 1f) }
    LaunchedEffect(Unit) { at.animateTo(1f, tween(if (still) 150 else 450, easing = Settle)) }
    return graphicsLayer {
        alpha = at.value.coerceAtMost(1f)
        if (!still) translationY = by.toPx() * (1 - at.value)
    }
}

/** One trade or post, and what people said about it. */
@Composable
fun ItemPage(ref: FloorItem.Ref) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val item = floor.items[ref]
    val mine = item?.by == floor.me?.id
    var replies by remember { mutableStateOf<List<FloorReply>?>(null) }
    var gone by remember { mutableStateOf(false) }
    var writing by rememberSaveable { mutableStateOf(false) }
    /** Null answers the trade or post itself. */
    var under by remember { mutableStateOf<FloorReply?>(null) }
    var text by rememberSaveable { mutableStateOf("") }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    var working by remember { mutableStateOf(false) }
    var removing by rememberSaveable { mutableStateOf(false) }
    val scroll = rememberScrollState()

    suspend fun load() {
        floor.attempt {
            val thread = floor.thread(ref)
            gone = thread == null
            replies = com.asheesh8.tradejournal.rules.FloorThread.order(thread?.replies.orEmpty())
        }
    }
    /** Comes back after a callout too, to show it. */
    val here = floor.top == FloorPage.Item(ref)
    LaunchedEffect(here) { if (here) load() }
    val count = replies?.size
    var had by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(count) {
        val before = had
        had = count
        if (before != null && count != null && count > before && under == null) {
            withFrameNanos {}
            withFrameNanos {}
            scroll.animateScrollTo(scroll.maxValue)
        }
    }
    fun work(job: suspend () -> Unit) {
        if (!working) {
            working = true
            pit.work {
                job()
                working = false
            }
        }
    }
    fun send() {
        val words = text.trim()
        val to = under
        if (words.isNotEmpty())
            work {
                if (
                    floor.attempt {
                        if (to == null) floor.service?.reply(ref, words)
                        else floor.service?.answer(to.under ?: to.id, words)
                    }
                ) {
                    text = ""
                    writing = false
                    load()
                }
            }
    }
    LocalPlatform.current.Back(writing || removing) {
        writing = false
        removing = false
    }

    Opened(
        {
            FloorTop(
                if (item == null || gone) null
                else
                    ({
                        if (mine) {
                            removing = true
                            writing = false
                        } else floor.open(FloorPage.Report(Reported(item)))
                    })
            )
        },
        {
            FloorTray(tabs = !writing) {
                if (removing)
                    Asked(
                        if (ref.kind == FloorItem.Kind.Trade) "Stop sharing this trade?" else "Take this down?",
                        if (ref.kind == FloorItem.Kind.Trade) "It stays in my own journal." else "The replies go too.",
                        if (ref.kind == FloorItem.Kind.Trade) "Stop sharing" else "Take it down",
                        { removing = false },
                        !working,
                    ) {
                        work {
                            if (floor.attempt { floor.service?.remove(ref) }) {
                                floor.drop(ref)
                                leave()
                            }
                        }
                    }
                else if (writing) {
                    Typing(under?.let { "Answer ${it.name}" } ?: "What do you want to say?", text) { text = it }
                    Row(Modifier.padding(vertical = 10.dp), Arrangement.spacedBy(20.dp)) {
                        Plain("Cancel") {
                            writing = false
                            text = ""
                        }
                        Button("Reply", enabled = !working && text.isNotBlank(), onClick = ::send)
                    }
                } else if (item != null && !gone)
                    Go("Reply") {
                        under = null
                        writing = true
                    }
            }
        },
    ) {
        Column(Modifier.fillMaxSize().settles(0.dp).background(LocalLook.current.ground)) {}
        Column(Modifier.fillMaxSize().verticalScroll(scroll)) {
            Hair(Modifier.settles(0.dp))
            if (gone)
                Words(
                    listOf(app("This"), mine("isn’t here"), app("any more.")),
                    50,
                    Modifier.page(20.dp).padding(top = 20.dp),
                )
            else if (item != null)
                FloorRow(
                    item,
                    opens = false,
                    modifier = Modifier.padding(top = 12.dp).lead(),
                    beside =
                        if (item.kind != FloorItem.Kind.Trade || mine) null
                        else
                            ({ share ->
                                Tap(
                                    { floor.open(FloorPage.CallOut(item.id, item.name)) },
                                    share,
                                    align = Alignment.Center,
                                ) {
                                    Short("Call it out", 16, weight = Bold)
                                }
                            }),
                )
            val said = replies
            if (said != null && !gone)
                Column(
                    Modifier.padding(horizontal = blockEdge).padding(top = 12.dp, bottom = 20.dp).settles(),
                    Arrangement.spacedBy(12.dp),
                ) {
                    val tops = said.filter { it.under == null }
                    Group(
                        if (tops.isEmpty()) "No replies yet"
                        else if (tops.size == 1) "1 reply" else "${tops.size} replies"
                    )
                    if (tops.isEmpty() && !mine) Block { Said("What would you tell ${item?.name ?: "them"}?") }
                    // What was here when the page opened stays put. What comes later moves in.
                    val first = remember { said.map { it.id }.toSet() }
                    for (reply in tops) key(reply.id) {
                        Block(Modifier.comes(60.dp, reply.id !in first)) {
                            Reply(
                                reply,
                                open == reply.id,
                                { open = if (open == reply.id) null else reply.id },
                                {
                                    under = reply
                                    writing = true
                                    open = null
                                },
                            ) {
                                work { if (floor.attempt { floor.service?.remove(reply) }) load() }
                            }
                            for (answer in said.filter { it.under == reply.id }) key(answer.id) {
                                Row(Modifier.comes(20.dp, answer.id !in first).padding(start = 28.dp)) {
                                    Column {
                                        Hair()
                                        Reply(
                                            answer,
                                            open == answer.id,
                                            { open = if (open == answer.id) null else answer.id },
                                            null,
                                        ) {
                                            work { if (floor.attempt { floor.service?.remove(answer) }) load() }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
        }
    }
}

/** What one person said. A tap shows what can be done about it. */
@Composable
private fun Reply(reply: FloorReply, open: Boolean, toggle: () -> Unit, answer: (() -> Unit)?, takeBack: () -> Unit) {
    val floor = LocalPit.current.floor
    val called = if (reply.kind == FloorReply.Kind.Callout) "Called it ${Callout.of(reply.reason).label}." else ""
    Tap(
        { floor.open(FloorPage.Person(reply.by)) },
        Modifier.fillMaxWidth(),
        says = "${reply.name}, ${onTheFloor(reply.at)}",
    ) {
        Box(Modifier.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 6.dp)) {
            Byline(reply.name, reply.photo, reply.at, size = 32.dp)
        }
    }
    Tap(
        toggle,
        Modifier.fillMaxWidth(),
        says = listOf(called, reply.body).filter { it.isNotEmpty() }.joinToString(" "),
        chosen = open,
        align = Alignment.TopStart,
    ) {
        BasicText(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = Bold)) { append(called) }
                if (called.isNotEmpty() && reply.body.isNotEmpty()) append(" ")
                append(reply.body)
            },
            Modifier.padding(start = 14.dp, end = 14.dp, bottom = 12.dp),
            style(18.sp, Regular, -0.005f).copy(lineHeight = 1.3.em),
        )
    }
    AnimatedVisibility(open) {
        Column {
            Hair()
            Row(Modifier.padding(horizontal = 14.dp), Arrangement.spacedBy(24.dp)) {
                if (answer != null && reply.kind == FloorReply.Kind.Callout) Linked("Answer", onClick = answer)
                if (reply.by == floor.me?.id) Linked("Take it back", onClick = takeBack)
                else
                    Linked("Report") {
                        toggle()
                        floor.open(FloorPage.Report(Reported(reply)))
                    }
            }
        }
    }
}

/** Calling a trade out is finishing a sentence. */
@Composable
fun CallOutPage(trade: String, name: String) {
    val pit = LocalPit.current
    val leave = LocalLeave.current
    var what by rememberSaveable { mutableStateOf<Callout?>(null) }
    var because by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    val chosen = what
    val phrases =
        listOf(app("$name, I call this")) +
            if (chosen == null) listOf(blank)
            else listOfNotNull(mine("${chosen.label}."), because.trim().takeIf { it.isNotEmpty() }?.let(::mine))
    Box(Modifier.settles(0.dp)) {
        Asking("", phrases, if (chosen == null) 76 else 60, leave, if (chosen == null) null else ({ what = null })) {
            if (chosen == null)
                Tray("About the trade, not the trader.") {
                    for (option in Callout.entries) Answer(option.label, 31, 47) { what = option }
                }
            else
                Tray("Say why, if you want to.") {
                    Typing("Because", because, 300) { because = it }
                    Button(
                        if (because.isBlank()) "Leave it at that" else "Say it",
                        Modifier.padding(vertical = 12.dp),
                        enabled = !working,
                    ) {
                        working = true
                        pit.work {
                            if (pit.floor.attempt { pit.floor.service?.callOut(trade, chosen, because.trim()) }) leave()
                            working = false
                        }
                    }
                }
        }
    }
}

/** Saying something to everyone. It is typed where it will be read: straight onto the page. */
@Composable
fun WritePage(stop: Floor.Stop) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val platform = LocalPlatform.current
    val look = LocalLook.current
    var text by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    val asks = remember { FocusRequester() }
    val picture = stop.picture
    // A little smaller with every word, so it never jumps from one size to the next.
    val size = maxOf(20f, 30 * sqrt(60f / maxOf(60, text.length))) * minOf(LocalDensity.current.fontScale, 1.6f)
    fun post() {
        working = true
        pit.work {
            if (floor.attempt { floor.service?.post(text.trim(), picture) }) {
                floor.scope = Floor.Scope.Everyone
                leave()
                floor.arrive()
            }
            working = false
        }
    }
    Opened(
        { Box(Modifier.settles(0.dp)) { TopBar("To everyone on the Floor") { Small("Cancel", onClick = leave) } } },
        {
            FloorTray(tabs = false) {
                if (text.length > MOST - 60)
                    Label("${(MOST - text.length).of("letter")} left", 15, Modifier.padding(bottom = 8.dp))
                Row(Modifier.padding(bottom = 12.dp), Arrangement.spacedBy(20.dp)) {
                    if (picture == null)
                        Plain("Add a picture") {
                            platform.pickPicture(CHART) { new ->
                                if (new == null) floor.problem = UNREADABLE else stop.picture = new
                            }
                        }
                    else Plain("Take it off") { stop.picture = null }
                    Button(
                        if (working) "Posting" else "Post it",
                        enabled = !working && (text.isNotBlank() || picture != null),
                        onClick = ::post,
                    )
                }
            }
        },
    ) {
        Column(
            Modifier.fillMaxSize()
                .settles(0.dp)
                .clickable(remember { MutableInteractionSource() }, null, onClickLabel = null) { asks.requestFocus() }
                .verticalScroll(rememberScrollState())
                .padding(bottom = 20.dp),
            Arrangement.spacedBy(16.dp),
        ) {
            BasicTextField(
                text,
                {
                    text = it.take(MOST)
                    floor.problem = null
                },
                Modifier.fillMaxWidth().page(20.dp).heightIn(min = 76.dp).focusRequester(asks).semantics {
                    contentDescription = "What happened?"
                },
                textStyle = style(size.dp.fixed, Regular, -0.01f).copy(lineHeight = 1.15.em),
                cursorBrush = SolidColor(look.mark),
                keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences),
                decorationBox = { typed ->
                    Box {
                        if (text.isEmpty())
                            Ink(look.soft) { OneLine("What happened?", size.dp.fixed, weight = Regular) }
                        typed()
                    }
                },
            )
            val shown = remember(picture) { picture?.let { platform.picture(it, CHART) } }
            if (shown != null)
                Image(shown, "My picture", Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
        }
    }
    LaunchedEffect(Unit) { asks.requestFocus() }
}

private const val MOST = 500
const val UNREADABLE = "That picture couldn’t be read. Try another one."

/** What everyone will see, before they see it. Nothing leaves the journal without this page. */
@Composable
fun SharePage(trade: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var item by remember { mutableStateOf<FloorItem?>(null) }
    var missing by remember { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    val ref = FloorItem.Ref(FloorItem.Kind.Trade, trade)
    suspend fun load() {
        missing = false
        pit.sync.now()
        floor.attempt { item = floor.thread(ref)?.item }
        missing = item == null
    }
    LaunchedEffect(Unit) { load() }
    val cancel = {
        pit.show(Tab.Journal)
        pit.page = Page.OneTrade(trade)
    }
    LocalPlatform.current.Back(true, cancel)
    fun share(on: Boolean) {
        working = true
        pit.work {
            if (floor.attempt { floor.service?.share(trade, on) }) {
                floor.scope = Floor.Scope.Everyone
                if (!on) floor.drop(ref)
                leave()
                // An older trade lands far down the feed, so it opens instead, the way the others see it.
                if (on) floor.open(FloorPage.Item(ref))
                floor.arrive()
            }
            working = false
        }
    }
    val shown = item
    Opened(
        { Box(Modifier.settles(0.dp)) { BackBar("Trade", cancel) } },
        {
            FloorTray {
                if (shown != null)
                    Button(
                        if (shown.shared) "Stop sharing it" else "Share it",
                        Modifier.padding(bottom = 4.dp),
                        enabled = !working,
                    ) {
                        share(!shown.shared)
                    }
                else if (missing) Button("Try again", Modifier.padding(bottom = 4.dp)) { pit.work { load() } }
            }
        },
    ) {
        Column(
            Modifier.fillMaxSize()
                .settles(0.dp)
                .background(LocalLook.current.ground)
                .verticalScroll(rememberScrollState())
                .padding(bottom = 20.dp),
            Arrangement.spacedBy(14.dp),
        ) {
            Hair()
            if (shown != null) {
                Words(
                    listOf(
                        app(
                            if (shown.shared) "Everyone on the Floor sees this:"
                            else "Everyone on the Floor will see this:"
                        )
                    ),
                    22,
                    Modifier.page(20.dp),
                )
                FloorRow(shown, opens = false, still = true)
                Words(
                    listOf(app("They won’t see which account it was, my check-in, or my other trades.")),
                    18,
                    Modifier.page(20.dp),
                )
            } else if (missing) {
                Words(listOf(app("This trade"), mine("isn’t in my account yet.")), 50, Modifier.page(20.dp))
                Words(
                    listOf(app("It goes there when there’s a connection. Then I can share it.")),
                    22,
                    Modifier.page(20.dp),
                )
            }
        }
    }
}

/** Reporting. It leaves this trader's screen at once, and goes to the people who run the app. */
@Composable
fun ReportPage(what: Reported) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val name = LocalPlatform.current.appName
    var sent by rememberSaveable { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    fun work(job: suspend () -> Unit) {
        if (!working) {
            working = true
            pit.work {
                job()
                working = false
            }
        }
    }
    /** What was reported is gone for this trader, so its own page goes too. */
    fun done() {
        floor.path.removeAll {
            (it.page as? FloorPage.Item)?.ref?.id == what.id || it.page == FloorPage.Request(what.id)
        }
        leave()
    }
    Box(Modifier.settles(0.dp)) {
        if (sent) {
            LocalPlatform.current.Back(true, ::done)
            Column(Modifier.fillMaxSize().belowClock()) {
                TopBar("Report") { Small("Done", onClick = ::done) }
                SentenceView(
                    listOf(
                        app("Thanks. It went to the people who run"),
                        mine("$name."),
                        app("They answer within a day."),
                    ),
                    60f,
                    Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
                    scrolls = true,
                )
                Tray("After a block, neither of us sees what the other writes. They aren’t told.") {
                    Button("Block ${what.name} too", Modifier.padding(top = 8.dp), enabled = !working) {
                        work {
                            if (floor.attempt { floor.service?.block(what.by, true) }) {
                                floor.drop(what.by)
                                floor.loadChats()
                                done()
                                if (floor.groups(what.by).isNotEmpty()) {
                                    floor.people[what.by] = what.name
                                    floor.open(FloorPage.Person(what.by))
                                }
                            }
                        }
                    }
                    Plain("That’s enough", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = ::done)
                }
            }
        } else
            Asking(
                "Report",
                if (what.kind == "person") listOf(mine(what.name), app("is"), blank)
                else listOf(mine(what.name), app("wrote something that’s"), blank),
                60,
                leave,
            ) {
                Tray("They aren’t told who reported it.") {
                    for (reason in ReportReason.entries) Answer(reason.label, 32, 56) {
                        work {
                            if (floor.attempt { floor.service?.report(what, reason) }) {
                                if (what.kind == "trade" || what.kind == "post")
                                    floor.drop(
                                        FloorItem.Ref(FloorItem.Kind.entries.first { it.key == what.kind }, what.id)
                                    )
                                sent = true
                            }
                        }
                    }
                }
            }
    }
}

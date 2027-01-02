package com.asheesh8.tradejournal.floor

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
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
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.Callout
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorReply
import com.asheesh8.tradejournal.data.floor.FloorThread
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Linked
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style
import kotlin.math.floor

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
            replies = FloorThread.order(thread?.replies.orEmpty())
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

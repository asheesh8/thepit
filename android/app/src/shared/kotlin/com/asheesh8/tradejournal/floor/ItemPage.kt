package com.asheesh8.tradejournal.floor

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.ScrollState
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
import androidx.compose.runtime.MutableState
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
import com.asheesh8.tradejournal.Pit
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

/** One trade or post and its replies, as the server knows them. */
private class ItemModel(private val pit: Pit, val ref: FloorItem.Ref) {
    private val floor = pit.floor

    /** Null until the first answer. */
    var replies by mutableStateOf<List<FloorReply>?>(null)
        private set

    var isGone by mutableStateOf(false)
        private set

    var isWorking by mutableStateOf(false)
        private set

    suspend fun load() {
        floor.attempt {
            val thread = floor.thread(ref)
            isGone = thread == null
            replies = FloorThread.order(thread?.replies.orEmpty())
        }
    }

    /** Answers the trade or post itself, or the reply [under] it. */
    fun send(words: String, under: FloorReply?, sent: () -> Unit) = workAlone {
        val isSent = floor.attempt {
            if (under == null) floor.service?.reply(ref, words)
            else floor.service?.answer(under.under ?: under.id, words)
        }
        if (isSent) {
            sent()
            load()
        }
    }

    fun takeBack(reply: FloorReply) = workAlone { if (floor.attempt { floor.service?.remove(reply) }) load() }

    fun takeDown(done: () -> Unit) = workAlone {
        if (floor.attempt { floor.service?.remove(ref) }) {
            floor.drop(ref)
            done()
        }
    }

    private fun workAlone(job: suspend () -> Unit) {
        if (isWorking) return
        isWorking = true
        pit.work {
            job()
            isWorking = false
        }
    }
}

/** What the trader is writing under a trade or post. */
private class ReplyDraft(isWriting: MutableState<Boolean>, text: MutableState<String>) {
    var isWriting by isWriting
    var text by text
    /** Null answers the trade or post itself. */
    var under by mutableStateOf<FloorReply?>(null)
        private set

    fun start(to: FloorReply?) {
        under = to
        isWriting = true
    }

    fun end() {
        isWriting = false
        text = ""
    }
}

@Composable
private fun rememberReplyDraft(): ReplyDraft {
    val isWriting = rememberSaveable { mutableStateOf(false) }
    val text = rememberSaveable { mutableStateOf("") }
    return remember { ReplyDraft(isWriting, text) }
}

/** One trade or post, and what people said about it. */
@Composable
fun ItemPage(ref: FloorItem.Ref) {
    val pit = LocalPit.current
    val floor = pit.floor
    val item = floor.items[ref]
    val isMine = item?.by == floor.me?.id
    val model = remember { ItemModel(pit, ref) }
    val draft = rememberReplyDraft()
    var removing by rememberSaveable { mutableStateOf(false) }
    val scroll = rememberScrollState()
    // Comes back after a callout too, to show it.
    val isHere = floor.top == FloorPage.Item(ref)
    LaunchedEffect(isHere) { if (isHere) model.load() }
    ScrollToNewReply(model.replies?.size, scroll, isAnswer = { draft.under != null })
    LocalPlatform.current.Back(draft.isWriting || removing) {
        draft.isWriting = false
        removing = false
    }
    val askForMore = {
        if (isMine) {
            removing = true
            draft.isWriting = false
        } else if (item != null) floor.open(FloorPage.Report(Reported(item)))
    }
    Opened(
        { FloorTop(if (item == null || model.isGone) null else askForMore) },
        {
            FloorTray(tabs = !draft.isWriting) {
                when {
                    removing -> AskToTakeDown(model) { removing = false }
                    draft.isWriting -> WriteReply(model, draft)
                    item != null && !model.isGone -> Go("Reply") { draft.start(to = null) }
                }
            }
        },
    ) {
        Column(Modifier.fillMaxSize().settles(0.dp).background(LocalLook.current.ground)) {}
        Column(Modifier.fillMaxSize().verticalScroll(scroll)) {
            Hair(Modifier.settles(0.dp))
            if (model.isGone) NotHereAnyMore() else if (item != null) TheItem(item, isMine)
            val replies = model.replies
            if (replies != null && !model.isGone) Replies(replies, model, draft, item, isMine)
        }
    }
}

/** An answer shows up where it belongs, which is on the screen already. Any other reply is at the bottom. */
@Composable
private fun ScrollToNewReply(count: Int?, scroll: ScrollState, isAnswer: () -> Boolean) {
    var countBefore by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(count) {
        val before = countBefore
        countBefore = count
        if (before != null && count != null && count > before && !isAnswer()) {
            withFrameNanos {}
            withFrameNanos {}
            scroll.animateScrollTo(scroll.maxValue)
        }
    }
}

@Composable
private fun AskToTakeDown(model: ItemModel, keep: () -> Unit) {
    val leave = LocalLeave.current
    val takeDown = { model.takeDown(leave) }
    if (model.ref.kind == FloorItem.Kind.Trade)
        Asked(
            "Stop sharing this trade?",
            "It stays in my own journal.",
            "Stop sharing",
            keep,
            !model.isWorking,
            takeDown,
        )
    else Asked("Take this down?", "The replies go too.", "Take it down", keep, !model.isWorking, takeDown)
}

@Composable
private fun WriteReply(model: ItemModel, draft: ReplyDraft) {
    Typing(draft.under?.let { "Answer ${it.name}" } ?: "What do you want to say?", draft.text) { draft.text = it }
    Row(Modifier.padding(vertical = 10.dp), Arrangement.spacedBy(20.dp)) {
        Plain("Cancel", onClick = draft::end)
        Button("Reply", enabled = !model.isWorking && draft.text.isNotBlank()) {
            model.send(draft.text.trim(), draft.under, sent = draft::end)
        }
    }
}

@Composable
private fun NotHereAnyMore() =
    Words(
        listOf(app("This"), mine("isn’t here"), app("any more.")),
        50,
        Modifier.page(20.dp).padding(top = 20.dp),
    )

/** Someone else's trade can be called out. */
@Composable
private fun TheItem(item: FloorItem, isMine: Boolean) {
    val floor = LocalPit.current.floor
    val callOut: @Composable (Modifier) -> Unit = { share ->
        Tap({ floor.open(FloorPage.CallOut(item.id, item.name)) }, share, align = Alignment.Center) {
            Short("Call it out", 16, weight = Bold)
        }
    }
    val canCallOut = item.kind == FloorItem.Kind.Trade && !isMine
    FloorRow(
        item,
        opens = false,
        modifier = Modifier.padding(top = 12.dp).lead(),
        beside = if (canCallOut) callOut else null,
    )
}

/** Each reply is a block, with the answers to it inside. */
@Composable
private fun Replies(all: List<FloorReply>, model: ItemModel, draft: ReplyDraft, item: FloorItem?, isMine: Boolean) {
    val replies = all.filter { it.under == null }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    val toggle = { id: String -> open = if (open == id) null else id }
    // What was here when the page opened stays put. What comes later moves in.
    val first = remember { all.map { it.id }.toSet() }
    Column(
        Modifier.padding(horizontal = blockEdge).padding(top = 12.dp, bottom = 20.dp).settles(),
        Arrangement.spacedBy(12.dp),
    ) {
        Group(
            when (replies.size) {
                0 -> "No replies yet"
                1 -> "1 reply"
                else -> "${replies.size} replies"
            }
        )
        if (replies.isEmpty() && !isMine) Block { Said("What would you tell ${item?.name ?: "them"}?") }
        for (reply in replies) key(reply.id) {
            Block(Modifier.comes(60.dp, reply.id !in first)) {
                val answer = {
                    draft.start(to = reply)
                    open = null
                }
                Reply(reply, open == reply.id, { toggle(reply.id) }, answer) { model.takeBack(reply) }
                for (under in all.filter { it.under == reply.id }) key(under.id) {
                    Row(Modifier.comes(20.dp, under.id !in first).padding(start = 28.dp)) {
                        Column {
                            Hair()
                            Reply(under, open == under.id, { toggle(under.id) }, null) { model.takeBack(under) }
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

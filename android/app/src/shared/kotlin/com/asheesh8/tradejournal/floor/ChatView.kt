package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.CallRoom
import com.asheesh8.tradejournal.data.calls.CallWords
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalMargin
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.pause
import java.time.Duration
import java.util.UUID
import kotlin.math.floor
import kotlinx.coroutines.CancellationException

/** One chat. */
@Composable
fun ChatView(id: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val look = LocalLook.current
    val me = floor.me ?: return
    val chat = floor.chats?.firstOrNull { it.id == id }
    var lines by remember { mutableStateOf<List<Sent>?>(null) }
    var text by rememberSaveable { mutableStateOf("") }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    /** One of us stopped following the other. What was said can still be read. */
    var closed by remember { mutableStateOf(false) }
    var leaving by rememberSaveable { mutableStateOf(false) }
    val list = rememberLazyListState()

    fun take(new: List<FloorMessage>) {
        var all = lines.orEmpty()
        for (message in new) if (all.none { it.message.id == message.id }) {
            // It was sent from here, and this answer came first.
            val i = all.indexOfFirst {
                it.state == Sent.State.Sending && it.message.by == message.by && it.message.body == message.body
            }
            all =
                if (i >= 0) all.toMutableList().also { it[i] = it[i].copy(message = message, state = Sent.State.Done) }
                else all + Sent(message.id, message)
        }
        lines = all
    }
    suspend fun load() {
        val since = lines?.lastOrNull { it.state == Sent.State.Done }?.message?.at
        val ask: suspend () -> Unit = {
            floor.service?.messages(id, since)?.let { new ->
                take(new)
                new.lastOrNull()?.let { floor.saw(it, id) }
            }
        }
        // Said once, not every three seconds.
        if (lines == null) {
            if (!floor.attempt(ask)) lines = emptyList()
        } else
            try {
                ask()
            } catch (stopped: kotlinx.coroutines.CancellationException) {
                throw stopped
            } catch (_: Exception) {}
    }
    LaunchedEffect(id) {
        if (floor.chats?.any { it.id == id } != true) floor.loadChats()
        while (true) {
            if (floor.top == FloorPage.Chat(id)) load()
            pause(3)
        }
    }
    LaunchedEffect(chat?.id) {
        val other = chat?.takeIf { !it.group }?.people?.firstOrNull() ?: return@LaunchedEffect
        try {
            floor.service?.person(other.id)?.let { closed = !it.canWrite }
        } catch (stopped: kotlinx.coroutines.CancellationException) {
            throw stopped
        } catch (_: Exception) {}
    }
    fun change(key: String, to: (Sent) -> Sent) {
        lines = lines?.map { if (it.key == key) to(it) else it }
    }
    fun deliver(line: Sent) = pit.work {
        var sent: FloorMessage? = null
        floor.attempt {
            try {
                sent = floor.service?.send(line.message.body, id)
            } catch (refused: Server.Failure.Refused) {
                if (chat?.group == false) closed = true else throw refused
            }
        }
        val done = sent
        if (done != null) {
            change(line.key) {
                it.copy(
                    state = Sent.State.Done,
                    message =
                        if (lines.orEmpty().any { other -> other.key != line.key && other.message.id == done.id })
                            it.message
                        else done,
                )
            }
            floor.saw(done, id)
        } else change(line.key) { if (it.state == Sent.State.Sending) it.copy(state = Sent.State.Failed) else it }
    }
    fun send() {
        val words = text.trim()
        if (words.isEmpty() || lines == null) return
        text = ""
        val line =
            Sent(
                UUID.randomUUID().toString(),
                FloorMessage(UUID.randomUUID().toString(), me.id, me.name, words, Clock.now),
                Sent.State.Sending,
            )
        lines = lines.orEmpty() + line
        deliver(line)
    }
    val newest = lines?.lastOrNull()?.key
    var seen by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(newest) {
        if (seen != null && newest != null) list.animateScrollToItem(0)
        seen = newest
    }
    val first = remember(lines == null) { lines.orEmpty().map { it.key }.toSet() }

    LocalPlatform.current.Back(leaving) { leaving = false }
    val focus = LocalFocusManager.current
    fun call(chat: FloorChat) {
        focus.clearFocus()
        pit.work { pit.calls?.start(CallRoom(chat)) }
    }
    Opened(
        {
            Row(
                Modifier.fillMaxWidth()
                    .padding(start = LocalMargin.current - 6.dp, end = LocalMargin.current)
                    .heightIn(min = 60.dp),
                Arrangement.spacedBy(4.dp),
                Alignment.CenterVertically,
            ) {
                Box(Modifier.settles(0.dp)) {
                    Tap(leave, says = "Back to Chats", tag = "back") { Chevron(back = true) }
                }
                val who = chat?.people?.firstOrNull()
                if (chat != null)
                    Tap(
                        {
                            if (who != null) {
                                floor.people[who.id] = who.name
                                floor.open(FloorPage.Person(who.id))
                            }
                        },
                        Modifier.weight(1f).lead(),
                        enabled = !chat.group && who != null,
                    ) {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Faces(chat, 40.dp)
                            Column {
                                OneLine(chat.name, 20.dp.fixed, tracking = -0.01f)
                                if (chat.group)
                                    Ink(look.soft) {
                                        Label((chat.people.map { it.name } + "me").listed(), 14, lines = 2)
                                    }
                            }
                        }
                    }
                val calls = pit.calls
                if (chat != null && calls != null && !closed)
                    Tap({ call(chat) }, says = "Call ${chat.name}", align = Alignment.CenterEnd) {
                        Picture(Symbol.Call)
                    }
            }
            if (chat?.group == true) GroupLinks(chat) { leaving = true }
        },
        {
            if (leaving && chat != null)
                FloorTray(tabs = false) {
                    Asked(
                        "Leave ${chat.name}?",
                        "I won’t see what they write after that.",
                        "Leave it",
                        { leaving = false },
                    ) {
                        pit.work { if (floor.part(chat, me.id)) leave() }
                    }
                }
            else if (closed)
                FloorTray(tabs = false) {
                    Label(
                        "We can’t write to each other unless we both follow each other.",
                        18,
                        Modifier.padding(bottom = 14.dp),
                        weight = Bold,
                    )
                }
            else
                FloorTray(tabs = false) {
                    Row(Modifier.padding(bottom = 10.dp), Arrangement.spacedBy(10.dp), Alignment.Bottom) {
                        On(look.onCard) {
                            Input(
                                if (chat == null) "Message" else "Message ${chat.name}",
                                text,
                                Modifier.weight(1f)
                                    .background(look.card)
                                    .border(1.dp, look.panelLine)
                                    .padding(horizontal = 14.dp),
                                2000,
                                lines = 4,
                                sentence = true,
                            ) {
                                text = it
                            }
                        }
                        Tap(
                            ::send,
                            Modifier.alpha(if (text.isBlank()) 0.35f else 1f)
                                .background(look.button)
                                .heightIn(min = 50.dp)
                                .padding(horizontal = 16.dp),
                            enabled = text.isNotBlank(),
                            align = Alignment.Center,
                        ) {
                            Ink(look.buttonInk) { Short("Send", 17, weight = Bold) }
                        }
                    }
                }
        },
    ) {
        Column(Modifier.fillMaxSize().settles().background(look.ground)) {
            Hair()
            val all = lines
            if (all != null && all.isEmpty())
                Words(listOf(app("Nothing written yet.")), 22, Modifier.page().padding(top = 16.dp))
            LazyColumn(Modifier.fillMaxSize(), list, PaddingValues(vertical = 8.dp), reverseLayout = true) {
                itemsIndexed(all.orEmpty().asReversed(), { _, line -> line.key }) { i, line ->
                    val before = all.orEmpty().getOrNull(all.orEmpty().size - 2 - i)
                    val pause = before == null || Duration.between(before.message.at, line.message.at).toMinutes() >= 10
                    val said = line.message.body
                    if (CallWords.isCall(said))
                        return@itemsIndexed CallStarted(line.message, pause) { chat?.let(::call) }
                    CallWords.findNotes(said)?.let {
                        return@itemsIndexed NotesFromCall(line.message, it, pause)
                    }
                    ChatMessage(
                        line,
                        pause,
                        chat?.takeIf { it.group && (pause || before?.message?.by != line.message.by) },
                        line.key !in first,
                        open == line.key,
                        { open = if (open == line.key) null else line.key },
                    ) {
                        change(line.key) { it.copy(state = Sent.State.Sending) }
                        deliver(line)
                    }
                }
            }
        }
    }
}

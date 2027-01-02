package com.asheesh8.tradejournal

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.CallRoom
import com.asheesh8.tradejournal.data.calls.CallWords
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.Relation
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.sentence
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlin.math.floor
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** Waits in real time, off the screen's own clock, which tests can stop and start. */
suspend fun pause(seconds: Long) = withContext(Dispatchers.Default) { delay(seconds * 1000) }

/** Every chat, newest first. Bold means it hasn't been read. */
@Composable
fun ChatsPage() {
    val pit = LocalPit.current
    val floor = pit.floor
    // Keeps up while it is being looked at.
    LaunchedEffect(Unit) {
        while (true) {
            if (floor.path.isEmpty() || floor.chats == null) floor.loadChats()
            pause(10)
        }
    }
    Column(Modifier.fillMaxSize().belowClock()) {
        TitleBar("Chats")
        Box(Modifier.weight(1f)) {
            Ground {
                val chats = floor.chats
                if (chats != null)
                    Block {
                        if (chats.isEmpty())
                            Words(
                                listOf(
                                    mine("No chats yet."),
                                    app("I can write to people I follow who follow me back."),
                                ),
                                18,
                                Modifier.padding(14.dp),
                            )
                        chats.forEachIndexed { i, chat ->
                            if (i > 0) Hair()
                            ChatRow(chat)
                        }
                    }
            }
        }
        FloorTray { Go("New chat") { floor.open(FloorPage.NewChat) } }
    }
}

/** A chat's face: theirs, or two of the group's. */
@Composable
private fun Faces(chat: FloorChat, size: Dp) {
    val two = chat.people.take(2)
    if (!chat.group || two.size < 2) Photo(chat.name, if (chat.group) two.firstOrNull()?.photo else chat.photo, size)
    else
        Box(Modifier.size(size)) {
            Photo(two[0].name, two[0].photo, size * 0.68f)
            Box(
                Modifier.align(Alignment.BottomEnd)
                    .background(LocalSurface.current.back)
                    .padding(start = 2.dp, top = 2.dp)
            ) {
                Photo(two[1].name, two[1].photo, size * 0.64f)
            }
        }
}

@Composable
private fun ChatRow(chat: FloorChat) {
    val floor = LocalPit.current.floor
    val surface = LocalSurface.current
    val new = floor.isNew(chat)
    var top by remember { mutableStateOf(0f) }
    val line = describeLast(chat, floor.me?.id)
    Tap(
        { floor.open(FloorPage.Chat(chat.id), chat.id, top) },
        Modifier.fillMaxWidth().heightIn(min = 76.dp),
        says = "${chat.name}, ${if (new) "new, " else ""}$line",
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp),
            Arrangement.spacedBy(12.dp),
            Alignment.CenterVertically,
        ) {
            Faces(chat, 48.dp)
            Column(Modifier.weight(1f).onGloballyPositioned { top = it.positionInRoot().y }) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.weight(1f)) { Short(chat.name, 18, weight = Bold) }
                    Ink(surface.soft) { Short(onTheFloor(chat.at), 14) }
                }
                Row(Modifier.padding(top = 2.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    Ink(if (new) surface.ink else surface.soft) {
                        Label(line, 16, Modifier.weight(1f), weight = if (new) Bold else Regular, lines = 1)
                    }
                    if (new)
                        Box(Modifier.background(surface.button).padding(horizontal = 6.dp, vertical = 1.dp)) {
                            Ink(surface.buttonInk) { Short("New", 13, weight = Bold) }
                        }
                }
            }
        }
    }
}

private fun describeLast(chat: FloorChat, me: String?): String {
    val last = chat.last ?: return "Nothing written yet"
    val isMine = last.by == me
    val words = CallWords.shorten(last.body)
    return when {
        CallWords.isCall(last.body) -> if (isMine) "I $words" else "${last.name} $words"
        isMine -> "Me: $words"
        chat.group -> "${last.name}: $words"
        else -> words
    }
}

/** A message keeps its own key from the moment it is sent, so it doesn't jump when the server has it. */
private data class Sent(val key: String, val message: FloorMessage, val state: State = State.Done) {
    enum class State {
        Sending,
        Done,
        Failed,
    }
}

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
                    Message(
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

@Composable
private fun Message(
    line: Sent,
    pause: Boolean,
    /** Names who wrote it, in a group. */
    group: FloorChat?,
    moves: Boolean,
    open: Boolean,
    toggle: () -> Unit,
    again: () -> Unit,
) {
    val floor = LocalPit.current.floor
    val look = LocalLook.current
    val message = line.message
    val mine = message.by == floor.me?.id
    Column(Modifier.fillMaxWidth().padding(horizontal = blockEdge)) {
        if (pause) WhenSaid(message.at)
        if (group != null && !mine)
            Row(Modifier.padding(top = 6.dp, bottom = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Photo(message.name, group.people.firstOrNull { it.id == message.by }?.photo, 24.dp)
                Short(message.name, 15, weight = Bold)
            }
        // My words come up out of the panel where I typed them.
        Column(
            Modifier.align(if (mine) Alignment.End else Alignment.Start)
                .comes(if (mine) 90.dp else 14.dp, moves)
                .padding(start = if (mine) 64.dp else 0.dp, end = if (mine) 0.dp else 64.dp, top = 4.dp, bottom = 4.dp),
            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
        ) {
            if (mine)
                Ink(look.saidInk) {
                    Typed(
                        message.body,
                        18,
                        Modifier.background(look.said).padding(horizontal = 14.dp, vertical = 10.dp),
                    )
                }
            else
                On(look.onCard) {
                    Tap(
                        toggle,
                        Modifier.background(look.card).border(1.dp, look.line),
                        says = "${message.name}: ${message.body}",
                        chosen = open,
                    ) {
                        Typed(message.body, 18, Modifier.padding(horizontal = 14.dp, vertical = 10.dp))
                    }
                }
            if (line.state == Sent.State.Failed) Linked("Not sent. Try again", onClick = again)
            AnimatedVisibility(open) {
                Linked("Report") {
                    toggle()
                    floor.open(FloorPage.Report(Reported(message)))
                }
            }
        }
    }
}

@Composable
private fun ColumnScope.WhenSaid(at: Instant) {
    val day = onTheFloor(at)
    val time = LocalPlatform.current.time(at)
    val words = if (day == time) time else "$day, $time"
    val place = Modifier.align(Alignment.CenterHorizontally).padding(top = 12.dp, bottom = 8.dp)
    Ink(LocalLook.current.soft) { Label(words, 14, place) }
}

/** What a group can do besides writing. */
@Composable
private fun GroupLinks(chat: FloorChat, leave: () -> Unit) {
    val pit = LocalPit.current
    if (pit.calls == null && chat.mine) return
    Ends(Modifier.page().settles(0.dp)) {
        if (pit.calls != null)
            Linked("Notes we share", align = Alignment.CenterStart) { pit.floor.open(FloorPage.SharedNotes(chat.id)) }
        // Whoever made the group can't leave it.
        if (!chat.mine) Linked("Leave", align = Alignment.CenterEnd, onClick = leave)
    }
}

/** Tapping it joins the call while it goes on, and calls back after. */
@Composable
private fun CallStarted(message: FloorMessage, pause: Boolean, call: () -> Unit) {
    val pit = LocalPit.current
    val who = if (message.by == pit.floor.me?.id) "I" else message.name
    Column(Modifier.fillMaxWidth().padding(horizontal = blockEdge)) {
        if (pause) WhenSaid(message.at)
        Tap(call, Modifier.fillMaxWidth(), enabled = pit.calls != null, align = Alignment.Center) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Picture(Symbol.Call, 20.dp)
                Short("$who started a call", 17, weight = Bold)
            }
        }
    }
}

@Composable
private fun NotesFromCall(message: FloorMessage, notes: String, pause: Boolean) {
    val isMine = message.by == LocalPit.current.floor.me?.id
    Column(Modifier.fillMaxWidth().padding(horizontal = blockEdge)) {
        if (pause) WhenSaid(message.at)
        Block(Modifier.padding(vertical = 6.dp)) {
            val title = if (isMine) "My notes from the call" else "${message.name}’s notes from the call"
            Label(title, 15, Modifier.padding(start = 14.dp, top = 12.dp, end = 14.dp), weight = Bold)
            Said(notes)
        }
    }
}

/** One person is a chat. More is a group with a name. */
@Composable
fun NewChatPage() {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var people by remember { mutableStateOf<List<FloorPerson>?>(null) }
    var chosen by remember { mutableStateOf(emptyList<FloorPerson>()) }
    var naming by remember { mutableStateOf(false) }
    var title by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { floor.attempt { people = floor.service?.people(relation = Relation.Mutual) } }
    fun start() {
        val first = chosen.firstOrNull() ?: return
        working = true
        pit.work {
            floor.attempt {
                val service = floor.service ?: return@attempt
                val chat =
                    if (chosen.size > 1) service.group(title.trim(), chosen.map { it.id })
                    else service.chatWith(first.id)
                floor.loadChats()
                leave()
                floor.open(FloorPage.Chat(chat))
            }
            working = false
        }
    }
    val phrases =
        if (naming) listOf(app("We’re"), if (title.isBlank()) blank else mine(title.trim().ended))
        else listOf(app("I’m talking to"), if (chosen.isEmpty()) blank else mine("${chosen.map { it.name }.listed()}."))
    Box(Modifier.settles(0.dp)) {
        Asking("New chat", phrases, 72, leave, if (naming) ({ naming = false }) else null) {
            if (naming)
                Tray("What’s the group called?") {
                    Typing("The group’s name", title, 40) { title = it }
                    Button(
                        "Open the group",
                        Modifier.padding(vertical = 12.dp),
                        enabled = title.isNotBlank() && !working,
                        onClick = ::start,
                    )
                }
            else
                Tray(
                    if (people?.isEmpty() == true) "Nobody yet. Chats open when two people follow each other."
                    else "People I follow who follow me back."
                ) {
                    Many(290) {
                        for (person in people.orEmpty()) {
                            val on = person in chosen
                            Tap(
                                { chosen = if (on) chosen - person else chosen + person },
                                Modifier.fillMaxWidth().heightIn(min = 58.dp),
                                says = person.name,
                                chosen = on,
                            ) {
                                Row(
                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Photo(person.name, person.photo, 40.dp)
                                    Box(Modifier.weight(1f)) {
                                        OneLine(person.name, 28.dp.fixed, weight = if (on) Bold else Regular)
                                    }
                                    if (on) Check()
                                }
                            }
                            Hair()
                        }
                    }
                    if (people?.isEmpty() == true)
                        Button("Find someone", Modifier.padding(vertical = 12.dp)) {
                            leave()
                            floor.open(FloorPage.People)
                        }
                    else
                        Button(
                            if (chosen.size > 1) "Name the group"
                            else chosen.firstOrNull()?.let { "Write to ${it.name}" } ?: "Who with?",
                            Modifier.padding(vertical = 12.dp),
                            enabled = chosen.isNotEmpty() && !working,
                        ) {
                            if (chosen.size > 1) naming = true else start()
                        }
                }
        }
    }
}

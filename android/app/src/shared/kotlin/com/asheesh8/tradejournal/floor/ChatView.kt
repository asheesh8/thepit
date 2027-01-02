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
import androidx.compose.runtime.MutableState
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
import com.asheesh8.tradejournal.data.floor.FloorMe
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
import kotlin.math.floor

/** One chat. */
@Composable
fun ChatView(id: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val me = floor.me ?: return
    val chat = floor.chats?.firstOrNull { it.id == id }
    val talk = remember { ChatLines(pit, id) }
    var leaving by rememberSaveable { mutableStateOf(false) }
    // Kept here, so a question about leaving doesn't throw away what was half written.
    val draft = rememberSaveable { mutableStateOf("") }
    LaunchedEffect(id) {
        if (floor.chats?.any { it.id == id } != true) floor.loadChats()
        while (true) {
            if (floor.top == FloorPage.Chat(id)) talk.load()
            pause(3)
        }
    }
    LaunchedEffect(chat?.id) { chat?.let { talk.checkIfClosed(it) } }
    LocalPlatform.current.Back(leaving) { leaving = false }
    val focus = LocalFocusManager.current
    val call = { with: FloorChat ->
        focus.clearFocus()
        pit.work { pit.calls?.start(CallRoom(with)) }
    }
    Opened(
        {
            ChatTop(chat, canCall = !talk.isClosed, call)
            if (chat?.group == true) GroupLinks(chat) { leaving = true }
        },
        {
            FloorTray(tabs = false) {
                when {
                    leaving && chat != null -> AskToLeave(chat, me) { leaving = false }
                    talk.isClosed -> CannotWrite()
                    else -> WriteInChat(talk, chat, me, draft)
                }
            }
        },
    ) {
        WhatWasSaid(talk, chat) { chat?.let(call) }
    }
}

/** The way back, who it is with, and a button to call them. */
@Composable
private fun ChatTop(chat: FloorChat?, canCall: Boolean, call: (FloorChat) -> Unit) =
    Row(
        Modifier.fillMaxWidth()
            .padding(start = LocalMargin.current - 6.dp, end = LocalMargin.current)
            .heightIn(min = 60.dp),
        Arrangement.spacedBy(4.dp),
        Alignment.CenterVertically,
    ) {
        Box(Modifier.settles(0.dp)) {
            Tap(LocalLeave.current, says = "Back to Chats", tag = "back") { Chevron(back = true) }
        }
        if (chat == null) return@Row
        WhoIsInChat(chat, Modifier.weight(1f).lead())
        if (LocalPit.current.calls != null && canCall)
            Tap({ call(chat) }, says = "Call ${chat.name}", align = Alignment.CenterEnd) { Picture(Symbol.Call) }
    }

/** Opens the page of the other person. A group has no page. */
@Composable
private fun WhoIsInChat(chat: FloorChat, modifier: Modifier) {
    val floor = LocalPit.current.floor
    val who = chat.people.firstOrNull()
    val open = {
        if (who != null) {
            floor.people[who.id] = who.name
            floor.open(FloorPage.Person(who.id))
        }
    }
    Tap(open, modifier, enabled = !chat.group && who != null) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Faces(chat, 40.dp)
            Column {
                OneLine(chat.name, 20.dp.fixed, tracking = -0.01f)
                if (chat.group)
                    Ink(LocalLook.current.soft) { Label((chat.people.map { it.name } + "me").listed(), 14, lines = 2) }
            }
        }
    }
}

@Composable
private fun AskToLeave(chat: FloorChat, me: FloorMe, stay: () -> Unit) {
    val pit = LocalPit.current
    val leave = LocalLeave.current
    Asked("Leave ${chat.name}?", "I won’t see what they write after that.", "Leave it", stay) {
        pit.work { if (pit.floor.part(chat, me.id)) leave() }
    }
}

@Composable
private fun CannotWrite() =
    Label(
        "We can’t write to each other unless we both follow each other.",
        18,
        Modifier.padding(bottom = 14.dp),
        weight = Bold,
    )

@Composable
private fun WriteInChat(talk: ChatLines, chat: FloorChat?, me: FloorMe, draft: MutableState<String>) {
    val look = LocalLook.current
    var text by draft
    val send = {
        val words = text.trim()
        if (words.isNotEmpty() && talk.lines != null) {
            text = ""
            talk.send(words, me)
        }
    }
    Row(Modifier.padding(bottom = 10.dp), Arrangement.spacedBy(10.dp), Alignment.Bottom) {
        On(look.onCard) {
            Input(
                if (chat == null) "Message" else "Message ${chat.name}",
                text,
                Modifier.weight(1f).background(look.card).border(1.dp, look.panelLine).padding(horizontal = 14.dp),
                2000,
                lines = 4,
                sentence = true,
            ) {
                text = it
            }
        }
        Tap(
            send,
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

/** The newest line is at the bottom, and a new one brings the page back there. */
@Composable
private fun WhatWasSaid(talk: ChatLines, chat: FloorChat?, call: () -> Unit) {
    val lines = talk.lines
    val all = lines.orEmpty()
    val newest = all.lastOrNull()?.key
    val list = rememberLazyListState()
    var seen by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(newest) {
        if (seen != null && newest != null) list.animateScrollToItem(0)
        seen = newest
    }
    // What was here when the chat opened stays put. What comes later moves in.
    val first = remember(lines == null) { all.map { it.key }.toSet() }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().settles().background(LocalLook.current.ground)) {
        Hair()
        if (lines != null && lines.isEmpty())
            Words(listOf(app("Nothing written yet.")), 22, Modifier.page().padding(top = 16.dp))
        LazyColumn(Modifier.fillMaxSize(), list, PaddingValues(vertical = 8.dp), reverseLayout = true) {
            itemsIndexed(all.asReversed(), { _, line -> line.key }) { i, line ->
                OneLineOfChat(
                    line,
                    before = all.getOrNull(all.size - 2 - i),
                    chat,
                    isNew = line.key !in first,
                    isOpen = open == line.key,
                    toggle = { open = if (open == line.key) null else line.key },
                    sendAgain = { talk.sendAgain(line) },
                    call,
                )
            }
        }
    }
}

/** A message, or a call that went through this chat. The time is said again after ten quiet minutes. */
@Composable
private fun OneLineOfChat(
    line: Sent,
    before: Sent?,
    chat: FloorChat?,
    isNew: Boolean,
    isOpen: Boolean,
    toggle: () -> Unit,
    sendAgain: () -> Unit,
    call: () -> Unit,
) {
    val message = line.message
    val isPause = before == null || Duration.between(before.message.at, message.at).toMinutes() >= 10
    val notes = CallWords.findNotes(message.body)
    when {
        CallWords.isCall(message.body) -> CallStarted(message, isPause, call)
        notes != null -> NotesFromCall(message, notes, isPause)
        else -> {
            val isNextPerson = isPause || before?.message?.by != message.by
            ChatMessage(line, isPause, chat?.takeIf { it.group && isNextPerson }, isNew, isOpen, toggle, sendAgain)
        }
    }
}

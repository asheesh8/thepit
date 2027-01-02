package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.CallWords
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.pause
import kotlin.math.floor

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
fun Faces(chat: FloorChat, size: Dp) {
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

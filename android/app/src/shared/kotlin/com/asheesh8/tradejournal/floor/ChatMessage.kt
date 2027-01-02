package com.asheesh8.tradejournal.floor

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ends
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Linked
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.page
import java.time.Instant
import kotlin.math.floor

@Composable
fun ChatMessage(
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
fun GroupLinks(chat: FloorChat, leave: () -> Unit) {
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
fun CallStarted(message: FloorMessage, pause: Boolean, call: () -> Unit) {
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
fun NotesFromCall(message: FloorMessage, notes: String, pause: Boolean) {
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

/** A message keeps its own key from the moment it is sent, so it doesn't jump when the server has it. */
data class Sent(val key: String, val message: FloorMessage, val state: State = State.Done) {
    enum class State {
        Sending,
        Done,
        Failed,
    }
}

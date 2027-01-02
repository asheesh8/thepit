package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.floor.Photo
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.page
import kotlin.math.floor

/** One other person: their face takes what room there is. */
@Composable
fun ColumnScope.OneFace(call: Call) {
    val calls = currentCalls()
    val picture = (calls.media as? ShownMedia)?.pictures?.firstOrNull()
    Column(Modifier.weight(1f).fillMaxWidth().page().padding(bottom = 12.dp)) {
        Box(Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
            if (picture != null) picture.Draw(Modifier.fillMaxSize().describe("Their camera"))
            else Face(call.room.name, call.room.other?.photo)
            MyCamera(Modifier.align(Alignment.TopEnd).padding(10.dp))
        }
        Gap(8)
        OneLine(call.room.name, 38.dp.fixed, Modifier.semantics { heading() })
        CallStatus(describeCall(calls, call), call)
        Warnings()
    }
}

/** Someone shows a screen. It gets the full width, and whatever height is left. */
@Composable
fun ColumnScope.SharedScreen(call: Call, screen: CallPicture) {
    val calls = currentCalls()
    val person = screen.person?.let(call.room::findPerson)
    val name = person?.name ?: call.room.name
    Box(Modifier.weight(1f).fillMaxWidth().background(LocalLook.current.ground).clipToBounds()) {
        screen.Draw(Modifier.fillMaxSize().describe("Their screen"))
        MyCamera(Modifier.align(Alignment.TopEnd).padding(10.dp))
    }
    Row(
        Modifier.fillMaxWidth().page().padding(vertical = 12.dp),
        Arrangement.spacedBy(14.dp),
        Alignment.CenterVertically,
    ) {
        Photo(name, person?.photo ?: call.room.other?.photo, 56.dp)
        Column {
            OneLine(name, 26.dp.fixed, Modifier.semantics { heading() })
            val words = if (call.isShowingScreen) "We’re both showing a screen" else "Showing a screen"
            CallStatus(words, call)
        }
    }
    Box(Modifier.page()) { Warnings() }
}

@Composable
fun ColumnScope.PeopleInGroup(call: Call) {
    val calls = currentCalls()
    val pit = LocalPit.current
    val me = pit.floor.me
    val media = calls.media as? ShownMedia
    val others = calls.people.filter { !it.equals(me?.id, ignoreCase = true) }.map { it to call.room.findPerson(it) }
    Column(Modifier.page()) {
        OneLine(call.room.name, 30.dp.fixed, Modifier.semantics { heading() })
        CallStatus(describeCall(calls, call), call)
    }
    Column(
        Modifier.weight(1f).verticalScroll(rememberScrollState()).page().padding(vertical = 12.dp),
        Arrangement.spacedBy(8.dp),
    ) {
        val tiles =
            others
                .sortedBy { it.second?.name }
                .map { (id, who) ->
                    GroupMember(
                        who?.name ?: "someone",
                        who?.photo,
                        media?.pictures?.firstOrNull { it.person == id },
                    )
                } +
                GroupMember(
                    "me",
                    me?.photo,
                    media?.mine.takeIf { call.isCameraOn },
                    letter = me?.name,
                )
        for (pair in tiles.chunked(2)) {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
                for (tile in pair) MemberTile(tile, Modifier.weight(1f))
                if (pair.size == 1) Box(Modifier.weight(1f))
            }
        }
    }
    // Under the faces and not among them, so it can't scroll away.
    Box(Modifier.page()) { Warnings() }
}

private class GroupMember(
    val name: String,
    val photo: String?,
    val camera: CallPicture?,
    /** Whose first letter stands in for a photo. */
    val letter: String? = null,
)

@Composable
private fun MemberTile(member: GroupMember, modifier: Modifier) {
    val says = if (member.camera == null) member.name else "${member.name}, camera on"
    Block(modifier.clearAndSetSemantics { contentDescription = says }) {
        Box(Modifier.fillMaxWidth().aspectRatio(1.15f).clipToBounds()) {
            if (member.camera != null) member.camera.Draw(Modifier.fillMaxSize())
            else Face(member.letter ?: member.name, member.photo)
        }
        Box(Modifier.heightIn(min = 34.dp).padding(horizontal = 10.dp), Alignment.CenterStart) {
            Short(member.name, 16, weight = Bold)
        }
    }
}

/** Photos are square. This one fills its place, so its sides may be cut. */
@Composable
private fun Face(name: String, photo: String?) =
    BoxWithConstraints(Modifier.fillMaxSize(), Alignment.Center) {
        val side = maxOf(maxWidth, maxHeight)
        Box(Modifier.requiredSize(side)) { Photo(name, photo, side) }
    }

@Composable
private fun MyCamera(modifier: Modifier) {
    val calls = currentCalls()
    val mine = (calls.media as? ShownMedia)?.mine ?: return
    if (calls.call?.isCameraOn != true) return
    Box(modifier.size(96.dp, 128.dp).clipToBounds().border(2.dp, LocalLook.current.line)) {
        mine.Draw(Modifier.fillMaxSize().padding(2.dp).describe("My camera"))
    }
}

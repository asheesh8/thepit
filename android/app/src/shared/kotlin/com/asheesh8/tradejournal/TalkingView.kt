package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Call
import com.asheesh8.tradejournal.rules.Calls
import com.asheesh8.tradejournal.rules.start
import kotlin.math.floor

/**
 * The call itself: who is in it, how long it goes on, and everything I can do about it in one
 * place.
 */
@Composable
fun TalkingView(call: Call, write: () -> Unit) {
    val calls = currentCalls()
    var hasMore by remember { mutableStateOf(false) }
    val media = calls.media as? ShownMedia
    val leave = { calls.isOpen = false }
    LocalPlatform.current.Back(true) { if (hasMore) hasMore = false else leave() }
    CallPage(
        panel = {
            if (hasMore) MoreOptions(call, media, write) { hasMore = false } else Switches(call)
        }
    ) {
        TalkingTop(leave) { hasMore = !hasMore }
        val screen = media?.pictures?.lastOrNull { it.isScreen }
        when {
            screen != null -> SharedScreen(call, screen)
            call.room.isGroup -> Group(call)
            else -> OneFace(call)
        }
    }
}

@Composable
private fun TalkingTop(leave: () -> Unit, openMore: () -> Unit) =
    Row(
        Modifier.fillMaxWidth()
            .padding(start = LocalMargin.current - 6.dp, end = LocalMargin.current),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f).padding(end = 12.dp)) {
            Tap(leave, says = "Keep using the app") {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Chevron(back = true)
                    Short("Keep using the app", 17, weight = Bold)
                }
            }
        }
        Tap(openMore, says = "More", align = Alignment.CenterEnd) {
            Short("More", 17, weight = Bold)
        }
    }

/** What I need less often than the microphone. */
@Composable
private fun MoreOptions(call: Call, media: ShownMedia?, write: () -> Unit, close: () -> Unit) {
    val notes = "Notes" to write
    val turn =
        "Turn the camera around" to
            {
                media?.turnCameraAround()
                close()
            }
    val calls = currentCalls()
    val pit = LocalPit.current
    val show =
        "Show my screen" to
            {
                pit.work { calls.showScreen() }
                close()
            }
    val options =
        listOfNotNull(show.takeIf { calls.canShowScreen }, notes, turn.takeIf { call.isCameraOn })
    Options(*options.toTypedArray(), close = close)
}

// Who is in it

/** One other person: their face takes what room there is. */
@Composable
private fun ColumnScope.OneFace(call: Call) {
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
        Status(describe(calls, call), call)
        Warnings()
    }
}

/** Someone shows a screen. It gets the full width, and whatever height is left. */
@Composable
private fun ColumnScope.SharedScreen(call: Call, screen: CallPicture) {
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
            val words =
                if (call.isShowingScreen) "We’re both showing a screen" else "Showing a screen"
            Status(words, call)
        }
    }
    Box(Modifier.page()) { Warnings() }
}

@Composable
private fun ColumnScope.Group(call: Call) {
    val calls = currentCalls()
    val pit = LocalPit.current
    val me = pit.floor.me
    val media = calls.media as? ShownMedia
    val others =
        calls.people
            .filter { !it.equals(me?.id, ignoreCase = true) }
            .map { it to call.room.findPerson(it) }
    Column(Modifier.page()) {
        OneLine(call.room.name, 30.dp.fixed, Modifier.semantics { heading() })
        Status(describe(calls, call), call)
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

private fun Modifier.describe(words: String) = clearAndSetSemantics { contentDescription = words }

// How it goes

private fun describe(calls: Calls, call: Call): String {
    val isGroup = call.room.isGroup
    return when (call.stage) {
        Call.Ringing -> "Calling"
        is Call.Talking ->
            when {
                isGroup -> "${calls.people.size} people"
                call.isShowingScreen -> "I’m showing my screen"
                else -> "On a call"
            }
        else -> if (isGroup) "Nobody else is here yet" else "Connecting"
    }
}

@Composable
private fun Status(words: String, call: Call) =
    Ink(LocalLook.current.soft) {
        Row {
            val stage = call.stage
            Short(if (stage is Call.Talking) "$words, " else words, 17)
            if (stage is Call.Talking) Elapsed(stage.since, 17, Medium)
        }
    }

/** What I should know while I talk. */
@Composable
private fun Warnings() {
    val calls = currentCalls()
    Column {
        if (calls.call?.isShowingScreen == true) ScreenWarning(calls::hideScreen)
        calls.problem?.let { Warning(it) }
    }
}

@Composable
private fun ScreenWarning(stop: () -> Unit) =
    Row(
        Modifier.fillMaxWidth().padding(bottom = 12.dp),
        Arrangement.spacedBy(12.dp),
        Alignment.CenterVertically,
    ) {
        Warning("They can see my whole screen. My balance too, if I open it.", Modifier.weight(1f))
        Tap(
            stop,
            Modifier.border(1.dp, LocalLook.current.ink).padding(horizontal = 18.dp),
            says = "Stop showing my screen",
            align = Alignment.Center,
        ) {
            Short("Stop", 17, weight = Bold)
        }
    }

/** A red bar stands beside it, so it isn't missed. */
@Composable
private fun Warning(words: String, modifier: Modifier = Modifier) {
    Label(
        words,
        16,
        modifier
            .padding(vertical = 8.dp)
            .marked(true)
            .padding(start = 16.dp, top = 2.dp, bottom = 2.dp),
        weight = Bold,
    )
}

// What I can do

@Composable
private fun Switches(call: Call) {
    val calls = currentCalls()
    val pit = LocalPit.current
    val line = LocalLook.current.panelLine
    Row(
        Modifier.fillMaxWidth().background(line).padding(1.dp).height(IntrinsicSize.Min),
        Arrangement.spacedBy(1.dp),
    ) {
        val even = Modifier.weight(1f).fillMaxHeight()
        Switch("Mute", Symbol.MicOff, call.isMuted, even) { calls.mute(!call.isMuted) }
        Switch("Speaker", Symbol.Speaker, call.isLoud, even) { calls.useLoudspeaker(!call.isLoud) }
        Switch("Camera", Symbol.Camera, call.isCameraOn, even) {
            pit.work { calls.useCamera(!call.isCameraOn) }
        }
    }
    Gap(12)
    HangUpButton(calls::hangUp)
    Gap(10)
}

/** One thing I can turn on or off. Dark means on. */
@Composable
private fun Switch(
    label: String,
    symbol: Symbol,
    isOn: Boolean,
    modifier: Modifier,
    turn: () -> Unit,
) {
    val look = LocalLook.current
    val back = if (isOn) look.on else look.card
    val says = "$label, ${if (isOn) "on" else "off"}"
    Tap(
        turn,
        modifier.background(back).heightIn(min = 66.dp),
        says = says,
        align = Alignment.Center,
    ) {
        Ink(if (isOn) look.onInk else look.ink) {
            Column(Modifier.padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Picture(symbol, 24.dp)
                Gap(4)
                Short(label, 15, weight = Bold)
            }
        }
    }
}

/** The words stand beside the red, because none ever stand on it. */
@Composable
private fun HangUpButton(hangUp: () -> Unit) {
    val look = LocalLook.current
    Tap(
        hangUp,
        Modifier.fillMaxWidth().background(look.card).border(1.dp, look.panelLine),
        says = "Hang up",
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(56.dp).background(look.mark), Alignment.Center) {
                Ink(look.onInk) { Picture(Symbol.HangUp, 26.dp, isFilled = true) }
            }
            Ink(look.ink) { Short("Hang up", 19, weight = Bold) }
        }
    }
}

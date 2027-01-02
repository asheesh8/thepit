package com.asheesh8.tradejournal.notices

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.notices.InterruptionChoices
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.fixed
import kotlin.math.floor

/** Whether the phone lets the app show notifications. */
enum class NotificationPermission {
    /** The app can still ask. */
    NotAsked,
    Granted,
    /** Only the trader can change it, in the phone's own settings. */
    Refused,
}

/** What may interrupt the trader. */
@Composable
fun InterruptionsView() {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val permission = platform.notificationPermission
    val isSignedIn = pit.floor.service?.isOpen == true
    val panel: @Composable () -> Unit = {
        if (permission == NotificationPermission.NotAsked)
            Button("Let ${platform.appName} notify me", Modifier.padding(bottom = 12.dp)) {
                platform.askToNotify()
            }
    }
    BlocksPage("What can interrupt me", { panel() }) {
        if (permission != NotificationPermission.Granted) NotAllowedYet(permission)
        Block {
            if (isSignedIn) SwitchesForOthers()
            val closing = "4:15 PM New York, if it’s still open."
            Switch("Close the day", closing, pit.interruptions.closeTheDay, isFirst = !isSignedIn) {
                copy(closeTheDay = !closeTheDay)
            }
        }
        if (isSignedIn) Quiet("Props, replies and follows never interrupt. They wait under the bell.")
        if (isSignedIn && !platform.isReachableWhenClosed)
            Quiet("This test version only hears about calls and messages while it’s open.")
    }
}

/** What other people can interrupt with. */
@Composable
private fun SwitchesForOthers() {
    val choices = LocalPit.current.interruptions
    Switch("Calls", "Rings like a phone call.", choices.calls, isFirst = true) {
        copy(calls = !calls)
    }
    Switch("Direct messages", "From people who follow me back.", choices.messages) {
        copy(messages = !messages)
    }
    Switch("Group chats", "Every message in my groups.", choices.groups) { copy(groups = !groups) }
}

/** The switches keep what I chose, so this says why they do nothing for now. */
@Composable
private fun NotAllowedYet(permission: NotificationPermission) {
    val platform = LocalPlatform.current
    Quiet("Nothing can interrupt me yet. My phone has to allow it first.")
    if (permission == NotificationPermission.Refused)
        Block {
            Detail(
                "Allow it in the phone’s settings",
                first = true,
                open = platform::openNotificationSettings,
            )
        }
}

@Composable
private fun Switch(
    name: String,
    about: String,
    isOn: Boolean,
    isFirst: Boolean = false,
    flip: InterruptionChoices.() -> InterruptionChoices,
) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val permission = platform.notificationPermission
    val turn = {
        pit.chooseInterruptions(pit.interruptions.flip())
        if (!isOn && permission == NotificationPermission.NotAsked) platform.askToNotify()
    }
    if (!isFirst) Hair()
    Tap(turn, Modifier.fillMaxWidth(), says = "$name, ${if (isOn) "on" else "off"}. $about") {
        val edges = Modifier.padding(horizontal = 14.dp, vertical = 11.dp)
        Row(edges, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Label(name, 18, weight = Bold)
                Ink(LocalSurface.current.soft) { Label(about, 15) }
            }
            OffAndOn(
                isOn,
                Modifier.alpha(if (permission == NotificationPermission.Granted) 1f else 0.4f),
            )
        }
    }
}

/** Both words, with the one that counts filled. */
@Composable
private fun OffAndOn(isOn: Boolean, modifier: Modifier) =
    Row(modifier.border(1.dp, LocalSurface.current.ink)) {
        Half("Off", isFilled = !isOn)
        Half("On", isFilled = isOn)
    }

@Composable
private fun Half(word: String, isFilled: Boolean) {
    val surface = LocalSurface.current
    val paper = if (isFilled) surface.ink else Color.Transparent
    Box(Modifier.size(42.dp, 34.dp).background(paper), Alignment.Center) {
        Ink(if (isFilled) surface.back else surface.ink) {
            OneLine(word, 15.dp.fixed, tracking = 0f)
        }
    }
}

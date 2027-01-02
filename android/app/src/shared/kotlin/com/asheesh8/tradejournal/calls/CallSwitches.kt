package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap

@Composable
fun Switches(call: Call) {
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

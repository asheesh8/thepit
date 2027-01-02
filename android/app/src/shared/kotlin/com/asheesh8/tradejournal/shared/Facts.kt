package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed

/** A thin line between two things side by side. */
@Composable fun Upright() = Box(Modifier.width(1.dp).fillMaxHeight().background(LocalLook.current.line))

/** One line of a block: what it is at the left, and what it says at the right. */
@Composable
fun Detail(
    name: String,
    value: String = "",
    first: Boolean = false,
    warns: Boolean = false,
    symbol: Symbol? = null,
    /** A tile at the left, in place of a symbol. */
    tile: (@Composable () -> Unit)? = null,
    /** The name as it is read aloud, when the one on the screen is shorter. */
    spokenName: String = name,
    open: (() -> Unit)?,
) {
    if (!first) Hair()
    val surface = LocalSurface.current
    val face: @Composable BoxScope.() -> Unit = {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            Arrangement.spacedBy(10.dp),
            Alignment.CenterVertically,
        ) {
            @Composable
            fun worth(modifier: Modifier = Modifier) =
                Ink(if (warns) surface.mark else surface.soft) { Label(value, 16, modifier, lines = 2) }
            if (symbol != null) Picture(symbol)
            tile?.invoke()
            if (stacked)
                Column(Modifier.weight(1f)) {
                    Label(name, 18, weight = Regular)
                    if (value.isNotEmpty()) worth()
                }
            else {
                Label(name, 18, Modifier.weight(1f), weight = Regular)
                if (value.isNotEmpty()) Box(Modifier.weight(valueShare(name, value)), Alignment.CenterEnd) { worth() }
            }
            if (open != null) Chevron()
        }
    }
    val tall = Modifier.fillMaxWidth().heightIn(min = 52.dp)
    if (open != null) Tap(open, tall, says = if (value.isEmpty()) spokenName else "$spokenName, $value", content = face)
    else Box(tall.semantics(mergeDescendants = true) {}, Alignment.CenterStart, content = face)
}

/** How wide the value is next to its name, which has 1. A short one such as "Off" leaves the name its line. */
private fun valueShare(name: String, value: String) =
    when {
        value.length < 8 -> 0.35f
        value.length < name.length -> 0.7f
        else -> 1.2f
    }

/** One line of a block where the words matter more than their name, which is small above them. */
@Composable
fun Told(
    name: String,
    words: String,
    first: Boolean = false,
    weight: androidx.compose.ui.text.font.FontWeight = Bold,
    open: (() -> Unit)? = null,
) {
    if (!first) Hair()
    val face: @Composable BoxScope.() -> Unit = {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            Arrangement.spacedBy(10.dp),
            Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Ink(LocalSurface.current.soft) { Label(name, 13) }
                BasicText(words, style = style(19.sp, weight, -0.01f).copy(lineHeight = 23.sp))
            }
            if (open != null) Chevron()
        }
    }
    val tall = Modifier.fillMaxWidth().heightIn(min = 54.dp)
    if (open != null) Tap(open, tall, says = "$name, $words", content = face)
    else Box(tall.semantics(mergeDescendants = true) {}, Alignment.CenterStart, content = face)
}

/** Plain words inside a block. */
@Composable
fun Said(text: String, size: Int = 18, modifier: Modifier = Modifier) =
    Typed(text, size, modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp))

/** A filled line at the bottom of a block: the one thing to do about it. */
@Composable
fun Foot(label: String, action: () -> Unit) =
    On(LocalSurface.current.let { Surface(it.ink, it.back, it.back, it.line, it.mark, it.back, it.ink) }) {
        Tap(action, Modifier.fillMaxWidth().background(LocalSurface.current.back), align = Alignment.Center) {
            Short(label, 16, weight = Bold)
        }
    }

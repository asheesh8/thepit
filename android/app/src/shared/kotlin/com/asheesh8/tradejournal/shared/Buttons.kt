package com.asheesh8.tradejournal.shared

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.floor.Hair

/** What this tab is for, in words and with a square button. */
@Composable
fun Go(label: String, done: Boolean = false, onClick: () -> Unit) {
    val surface = LocalSurface.current
    Tap(onClick, Modifier.fillMaxWidth(), says = label) {
        Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { OneLine(label, 28.dp.fixed) }
            Box(Modifier.size(38.dp).background(surface.button), Alignment.Center) {
                Ink(surface.buttonInk) { if (done) Check() else Plus() }
            }
        }
    }
    Hair()
}

/** A button on the panel. One is filled, and the other, if there is one, is only an outline. */
@Composable
fun Button(
    label: String,
    modifier: Modifier = Modifier,
    outlined: Boolean = false,
    enabled: Boolean = true,
    symbol: Symbol? = null,
    onClick: () -> Unit,
) {
    val surface = LocalSurface.current
    val filled = !outlined && enabled
    Tap(
        onClick,
        modifier
            .fillMaxWidth()
            .heightIn(min = 54.dp)
            .then(if (filled) Modifier.background(surface.button) else Modifier.border(1.5.dp, surface.button))
            .padding(horizontal = 10.dp),
        enabled = enabled,
        align = Alignment.Center,
    ) {
        Ink(if (filled) surface.buttonInk else surface.button) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (symbol != null) Picture(symbol, 22.dp)
                OneLine(label, 19.sp, tracking = 0f)
            }
        }
    }
}

/** Two of them side by side. */
@Composable
fun Beside(first: @Composable (Modifier) -> Unit, second: @Composable (Modifier) -> Unit) =
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
        first(Modifier.weight(1f))
        second(Modifier.weight(1f))
    }

/** The same, in more than one row. */
@Composable
fun CellRows(rows: List<List<Pair<String, () -> Unit>>>) {
    val look = LocalLook.current
    val surface = Surface(look.card, look.panelInk, look.soft, look.panelLine, look.mark, look.button, look.buttonInk)
    On(surface) {
        Column(Modifier.fillMaxWidth().background(surface.back).border(1.dp, surface.line)) {
            rows.forEachIndexed { i, cells ->
                if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(surface.line))
                CellRow(cells)
            }
        }
    }
}

@Composable
private fun CellRow(cells: List<Pair<String, () -> Unit>>) =
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
        cells.forEachIndexed { i, (label, action) ->
            if (i > 0) Box(Modifier.width(1.dp).fillMaxHeight().background(LocalSurface.current.line))
            Tap(
                action,
                Modifier.weight(1f).heightIn(min = 58.dp).padding(horizontal = 6.dp),
                align = Alignment.Center,
            ) {
                OneLine(label, 24.dp.fixed, tracking = -0.02f)
            }
        }
    }

/** A small thing to do, underlined. */
@Composable
fun Linked(label: String, modifier: Modifier = Modifier, align: Alignment = Alignment.Center, onClick: () -> Unit) =
    Tap(onClick, modifier, align = align) {
        BasicText(label, style = style(16.sp, Bold).copy(textDecoration = TextDecoration.Underline), maxLines = 1)
    }

/** How far along: one tick for each question. */
@Composable
fun Ticks(done: Int, all: Int) {
    val look = LocalLook.current
    Row(
        Modifier.fillMaxWidth().page().padding(bottom = 10.dp).height(4.dp).clearAndSetSemantics {},
        Arrangement.spacedBy(4.dp),
    ) {
        for (i in 0 until all) Box(
            Modifier.weight(1f).fillMaxHeight().background(if (i < done) look.ink else look.line)
        )
    }
}

/** The rare things to do about a page, in place of its button. They open from the three squares at the top. */
@Composable
fun Options(vararg options: Pair<String, () -> Unit>, close: () -> Unit) {
    for ((label, action) in options) {
        Answer(label, 27, 54, onClick = action)
    }
    Plain("Never mind", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = close)
}

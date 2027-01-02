package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.calls.liesUnderCallPicture
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.floor.Hair

// The pieces every screen is made of. A page opens with its name. Facts sit in blocks, a small label over a value.
// Anything with a chevron at its right opens something, and anything without one doesn't. The one thing to do is at the
/** Blocks reach a little further out than words do. */
val blockEdge: Dp
    @Composable get() = LocalMargin.current - 12.dp
/** With large text, facts that stood side by side go under each other. */
val stacked: Boolean
    @Composable get() = LocalDensity.current.fontScale > 1.3f

/** What blocks stand on. */
@Composable
fun Ground(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.fillMaxSize().background(LocalLook.current.ground)) {
        Hair()
        Column(
            Modifier.fillMaxSize()
                .liesUnderCallPicture()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = blockEdge)
                .padding(top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
            Arrangement.spacedBy(12.dp),
            content = content,
        )
    }

/** A page that says one thing at its top, with blocks under it. All of it scrolls. */
@Composable
private fun Sheet(top: @Composable ColumnScope.() -> Unit, blocks: @Composable ColumnScope.() -> Unit) {
    val look = LocalLook.current
    Column(
        Modifier.fillMaxSize().background(look.ground).liesUnderCallPicture().verticalScroll(rememberScrollState())
    ) {
        Column(Modifier.fillMaxWidth().background(look.paper).page(20.dp).padding(bottom = 14.dp), content = top)
        Hair()
        Column(
            Modifier.fillMaxWidth()
                .padding(horizontal = blockEdge)
                .padding(top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
            Arrangement.spacedBy(12.dp),
            content = blocks,
        )
    }
}

/** A square block. With [marked], a red bar stands at its left edge. */
@Composable
fun Block(modifier: Modifier = Modifier, marked: Boolean = false, content: @Composable ColumnScope.() -> Unit) =
    On(LocalLook.current.onCard) {
        Column(
            modifier
                .fillMaxWidth()
                .background(LocalSurface.current.back)
                .marked(marked)
                .border(1.dp, LocalSurface.current.line),
            content = content,
        )
    }

/** Names what the blocks under it are. */
@Composable
fun Group(name: String, end: String = "", modifier: Modifier = Modifier) =
    Ink(LocalSurface.current.soft) {
        Row(
            modifier.fillMaxWidth().padding(start = 2.dp, end = 2.dp, top = 4.dp).semantics(mergeDescendants = true) {
                heading()
            },
            Arrangement.spacedBy(12.dp),
        ) {
            Label(name, 15, Modifier.weight(1f))
            if (end.isNotEmpty()) Label(end, 15)
        }
    }

/** Answers of the same weight, in boxes side by side. */
@Composable fun Cells(vararg cells: Pair<String, () -> Unit>) = CellRows(listOf(cells.toList()))

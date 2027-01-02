package com.asheesh8.tradejournal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.start
import kotlin.math.floor

// The pieces every screen is made of. A page opens with its name. Facts sit in blocks, a small label over a value.
// Anything with a chevron at its right opens something, and anything without one doesn't. The one thing to do is at the
// bottom, in reach of a thumb.

/** Blocks reach a little further out than words do. */
val blockEdge: Dp
    @Composable get() = LocalMargin.current - 12.dp
/** With large text, facts that stood side by side go under each other. */
val stacked: Boolean
    @Composable get() = LocalDensity.current.fontScale > 1.3f

// Signs

@Composable
private fun Sign(
    width: Dp,
    height: Dp,
    modifier: Modifier = Modifier,
    line: Dp = 2.dp,
    draw: DrawScope.(Color, Stroke) -> Unit,
) {
    val ink = LocalInk.current
    Canvas(modifier.size(width, height)) { draw(ink, Stroke(line.toPx())) }
}

@Composable
fun Chevron(back: Boolean = false) =
    Ink(if (back) LocalInk.current else LocalSurface.current.soft) {
        Sign(10.dp, 16.dp) { ink, line ->
            val from = if (back) size.width * 0.85f else size.width * 0.15f
            val to = size.width - from
            drawPath(
                Path().apply {
                    moveTo(from, 1.5f)
                    lineTo(to, center.y)
                    lineTo(from, size.height - 1.5f)
                },
                ink,
                style = line,
            )
        }
    }

@Composable
fun Plus() =
    Sign(18.dp, 18.dp) { ink, line ->
        drawLine(ink, Offset(center.x, 0f), Offset(center.x, size.height), line.width)
        drawLine(ink, Offset(0f, center.y), Offset(size.width, center.y), line.width)
    }

@Composable
fun Check() =
    Sign(17.dp, 13.dp, line = 2.5.dp) { ink, line ->
        drawPath(
            Path().apply {
                moveTo(1f, size.height * 0.5f)
                lineTo(size.width * 0.35f, size.height - 2f)
                lineTo(size.width - 1f, 1f)
            },
            ink,
            style = line,
        )
    }

/** The red square means something is being left out. */
@Composable
fun FilterButton(isOn: Boolean, open: () -> Unit) {
    val mark = LocalSurface.current.mark
    Tap(open, says = if (isOn) "Show only, a filter is on" else "Show only", align = Alignment.Center) {
        Box(Modifier.newsMark(isOn, mark)) { Picture(Symbol.Filter) }
    }
}

/** A small red square at the top right corner: there is something here that isn't seen yet, or is being left out. */
fun Modifier.newsMark(isShown: Boolean, mark: Color) = drawBehind {
    if (isShown) drawRect(mark, Offset(size.width - 1.dp.toPx(), -2.dp.toPx()), Size(7.dp.toPx(), 7.dp.toPx()))
}

/** There is more to choose from under it. */
@Composable
fun Down() =
    Sign(9.dp, 6.dp, line = 1.6.dp) { ink, line ->
        drawPath(
            Path().apply {
                moveTo(1f, 1f)
                lineTo(center.x, size.height - 1.5f)
                lineTo(size.width - 1f, 1f)
            },
            ink,
            style = line,
        )
    }

@Composable
private fun Sliders() =
    Sign(24.dp, 24.dp) { ink, line ->
        for ((y, x) in listOf(6f to 15f, 12f to 9f, 18f to 15f)) {
            drawLine(ink, Offset(3.dp.toPx(), y.dp.toPx()), Offset(21.dp.toPx(), y.dp.toPx()), line.width)
            drawLine(ink, Offset(x.dp.toPx(), (y - 3).dp.toPx()), Offset(x.dp.toPx(), (y + 3).dp.toPx()), line.width)
        }
    }

@Composable
fun SettingsButton(open: () -> Unit) =
    Tap(open, says = "Settings", align = Alignment.CenterEnd) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Sliders()
            Short("Settings", 17, weight = Bold)
        }
    }

@Composable
fun MoreButton(open: () -> Unit, says: String = "More") = Tap(open, says = says, align = Alignment.CenterEnd) { Dots() }

@Composable
private fun Dots() =
    Sign(20.dp, 4.dp) { ink, _ ->
        for (i in 0..2) drawRect(ink, Offset(i * 8.dp.toPx(), 0f), Size(4.dp.toPx(), 4.dp.toPx()))
    }

// The top of a page

/** The top of each of the tabs: its name, and my photo, which opens my page. */
@Composable
fun TitleBar(title: String, beside: @Composable () -> Unit = {}) {
    val pit = LocalPit.current
    Row(Modifier.fillMaxWidth().page(18.dp).heightIn(min = 60.dp), verticalAlignment = Alignment.CenterVertically) {
        Title(title, null, Modifier.weight(1f))
        beside()
        NoticesBell()
        Tap({ pit.open(Page.Me) }, says = "My page", align = Alignment.CenterEnd) {
            pit.floor.me?.let { Photo(it.name, it.photo, 36.dp) } ?: Picture(Symbol.Person, 32.dp)
        }
    }
}

@Composable
private fun Title(title: String, sub: String?, modifier: Modifier, size: Int = 34) =
    Row(modifier.semantics(mergeDescendants = true) { heading() }, Arrangement.spacedBy(10.dp)) {
        Box(Modifier.weight(1f, fill = false).alignByBaseline()) { OneLine(title, size.dp.fixed, tracking = -0.03f) }
        if (sub != null && !stacked)
            Box(Modifier.alignByBaseline()) { Ink(LocalSurface.current.soft) { Short(sub, 16) } }
    }

/** The name of a page that was opened from another, under its way back. */
@Composable
fun Heading(title: String, sub: String? = null) =
    Title(
        title,
        sub,
        Modifier.fillMaxWidth().page().padding(top = 2.dp, bottom = 10.dp),
        if (title.length > 16) 30 else 34,
    )

/** The top of a page that was opened from another: where Back goes, and at the right the rare things to do about it. */
@Composable
fun BackBar(to: String, back: () -> Unit, more: (() -> Unit)? = null, end: @Composable RowScope.() -> Unit = {}) =
    Row(
        Modifier.fillMaxWidth()
            .padding(start = LocalMargin.current - 6.dp, end = LocalMargin.current)
            .heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f)) {
            Tap(back, says = "Back to $to", tag = "back") {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Chevron(back = true)
                    OneLine(to, minOf(17 * LocalDensity.current.fontScale, 23f).dp.fixed, tracking = 0f, smallest = 0f)
                }
            }
        }
        end()
        if (more != null) MoreButton(more)
    }

/** The same, for the journal's own pages, which know what is behind them. The phone's own Back goes there too. */
@Composable
fun Behind(more: (() -> Unit)? = null, end: @Composable RowScope.() -> Unit = {}) {
    val pit = LocalPit.current
    LocalPlatform.current.Back(true, pit::back)
    BackBar(pit.behind, pit::back, more, end)
}

/** The parts of a tab, by name. */
@Composable
fun Segments(names: List<String>, at: Int, size: Int = 22, set: (Int) -> Unit) {
    val surface = LocalSurface.current
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).page().padding(bottom = 4.dp),
        Arrangement.spacedBy(22.dp),
    ) {
        names.forEachIndexed { i, name ->
            Tap({ set(i) }, tag = "part $name", chosen = i == at) {
                Ink(if (i == at) surface.ink else surface.soft) {
                    Column(Modifier.width(IntrinsicSize.Max)) {
                        OneLine(name, size.dp.fixed, weight = if (i == at) Bold else Regular, tracking = -0.02f)
                        Box(
                            Modifier.fillMaxWidth()
                                .height(3.dp)
                                .background(if (i == at) surface.mark else Color.Transparent)
                        )
                    }
                }
            }
        }
    }
}

// The middle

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
fun Sheet(top: @Composable ColumnScope.() -> Unit, blocks: @Composable ColumnScope.() -> Unit) {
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

// The bottom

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

/** Answers of the same weight, in boxes side by side. */
@Composable fun Cells(vararg cells: Pair<String, () -> Unit>) = CellRows(listOf(cells.toList()))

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

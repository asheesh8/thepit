package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Photo
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.nameBehind
import com.asheesh8.tradejournal.notices.NoticesBell
import kotlin.math.floor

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
    BackBar(pit.nameBehind, pit::back, more, end)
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

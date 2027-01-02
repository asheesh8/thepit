package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.navigation.TabBar
import com.asheesh8.tradejournal.rules.Phrase
import kotlin.math.max

/** Leaves room for the clock and battery. */
@Composable fun Modifier.belowClock() = windowInsetsPadding(WindowInsets.statusBars)

/** The gesture bar, or the keyboard while it is open. */
@Composable
fun bottomSpace(): Dp = WindowInsets.navigationBars.union(WindowInsets.ime).asPaddingValues().calculateBottomPadding()

/** A row that puts its parts at both ends. */
@Composable
fun Ends(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) =
    Row(modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically, content)

/** Plain buttons side by side. Each gets its share of the line, and no more. */
@Composable
fun Choices(vararg buttons: Pair<String, () -> Unit>) =
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
        buttons.forEachIndexed { i, (label, action) ->
            Plain(
                label,
                Modifier.weight(label.length + 2f),
                align =
                    if (i == 0) Alignment.CenterStart
                    else if (i == buttons.lastIndex) Alignment.CenterEnd else Alignment.Center,
                onClick = action,
            )
        }
    }

/** The page, the panel, the tabs. */
@Composable
fun Screen(
    top: @Composable () -> Unit,
    panel: @Composable ColumnScope.() -> Unit = {},
    /** How far the panel's first line is from its edge. */
    above: Dp = 14.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val pit = LocalPit.current
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        top()
        if (pit.ledger.saveFailed || pit.store.saveFailed || pit.playbook.saveFailed)
            On(LocalLook.current.onPanel) {
                Tap(
                    {
                        pit.ledger.save()
                        pit.store.save()
                        pit.playbook.save()
                    },
                    Modifier.fillMaxWidth()
                        .background(LocalSurface.current.back)
                        .marked(true)
                        .page()
                        .padding(vertical = 12.dp),
                ) {
                    Label(
                        "This phone is full or locked, so the last thing you wrote isn’t saved. Tap to try again.",
                        16,
                    )
                }
            }
        Box(Modifier.fillMaxWidth().weight(1f), content = content)
        Hair()
        Tray(top = above) {
            panel()
            TabBar()
        }
    }
}

/** Words that scroll when they don't fit. */
@Composable
fun Scrolling(gap: Int = 20, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).page(20.dp).padding(bottom = 24.dp),
        Arrangement.spacedBy(gap.dp),
        content = content,
    )

/** A large tappable line on the panel. */
@Composable
private fun Shout(label: String, size: Int = 56, onClick: () -> Unit) =
    Answer(label, size, (size * 1.4f).toInt(), onClick = onClick)

/**
 * With a keyboard, the largest text and a small phone there can be no room left for a line. Half of one is worse than
 * none.
 */
private fun Modifier.wholeOrNothing() = layout { measurable, constraints ->
    val words = measurable.measure(constraints)
    layout(words.width, words.height) { if (words.height >= 56.dp.roundToPx()) words.place(0, 0) }
}

/** A question: the sentence so far on the page, the answers on the panel. */
@Composable
fun Asking(
    left: String,
    phrases: List<Phrase>,
    largest: Int,
    cancel: () -> Unit,
    back: (() -> Unit)? = null,
    /** Which question this is, and of how many. */
    at: Pair<Int, Int>? = null,
    answers: @Composable () -> Unit,
) {
    LocalPlatform.current.Back(true, back ?: cancel)
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        TopBar(if (back != null) "Back" else left, back) { Small("Cancel", onClick = cancel) }
        if (at != null) Ticks(at.first, at.second)
        SentenceView(
            phrases,
            largest.toFloat(),
            Modifier.weight(1f).wholeOrNothing().fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
            scrolls = true,
        )
        answers()
    }
}

/** A list of answers that scrolls inside the panel when there are many. */
@Composable
fun Many(most: Int, content: @Composable ColumnScope.() -> Unit) =
    Column(
        Modifier.heightIn(max = (most * LocalScale.current).dp).verticalScroll(rememberScrollState()),
        content = content,
    )

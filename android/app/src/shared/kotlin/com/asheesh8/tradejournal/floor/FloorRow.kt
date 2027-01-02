package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.log.TradeFace
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Upright
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.marked
import com.asheesh8.tradejournal.shared.style
import kotlin.math.abs
import kotlin.math.floor

/**
 * One post, as a square block. Every one has the same parts in the same order: who and when, the picture, what the
 * trade was, the words, then replies and props. In the feed a tap [opens] it. With [still] it is only there to look at.
 */
@Composable
fun FloorRow(
    item: FloorItem,
    opens: Boolean = true,
    still: Boolean = false,
    modifier: Modifier = Modifier,
    /** What stands at the left of the props. */
    beside: (@Composable (Modifier) -> Unit)? = null,
) =
    On(LocalLook.current.onCard) {
        val pit = LocalPit.current
        val floor = pit.floor
        val surface = LocalSurface.current
        var top by remember { mutableStateOf(0f) }
        val open = { floor.open(FloorPage.Item(item.ref), item.ref, top) }
        val kind =
            if (item.kind == FloorItem.Kind.Post) "Wrote a post"
            else if (item.practice == true) "Shared a backtest" else "Shared a trade"
        // Only in the feed. Its own page has all of it.
        val short = if (opens) item.beginning else null
        val words = short ?: item.body
        val next = item.next.orEmpty()
        // Read out as the sentence its trader would say.
        val spoken =
            listOf(
                    if (item.kind == FloorItem.Kind.Trade) item.sentence.spoken else "",
                    words,
                    if (next.isEmpty()) "" else "Next time: $next",
                    if (item.picture == null) "" else "With a picture.",
                    if (short == null) "" else "Read it all",
                )
                .filter { it.isNotEmpty() }
                .joinToString(" ")

        @Composable
        fun middle() =
            Column(Modifier.fillMaxWidth()) {
                item.picture?.let { Chart(it, item.name, if (opens) 440.dp else Dp.Infinity) }
                val said = words.isNotEmpty() || item.more != null || next.isNotEmpty()
                if (item.kind == FloorItem.Kind.Trade) {
                    Hair()
                    SharedTrade(item)
                    if (said) Hair()
                }
                if (said)
                    Column(
                        Modifier.fillMaxWidth()
                            .padding(
                                start = 14.dp,
                                end = 14.dp,
                                top = if (item.kind == FloorItem.Kind.Post && item.picture == null) 0.dp else 12.dp,
                                bottom = 14.dp,
                            ),
                        Arrangement.spacedBy(8.dp),
                    ) {
                        item.more?.let { Ink(surface.soft) { Label(it, 15) } }
                        if (words.isNotEmpty())
                            Typed(words, if (item.kind == FloorItem.Kind.Post && item.body.length <= 90) 22 else 18)
                        if (next.isNotEmpty())
                            BasicText(
                                buildAnnotatedString {
                                    withStyle(SpanStyle(fontWeight = Bold)) { append("Next time: ") }
                                    append(next)
                                },
                                style = style(17.sp, Regular).copy(lineHeight = 1.3.em),
                            )
                        if (short != null) Label("Read it all", 16, weight = Bold)
                    }
            }

        Column(
            modifier
                .padding(horizontal = blockEdge)
                .fillMaxWidth()
                .onGloballyPositioned { top = it.positionInRoot().y }
                .alpha(if (opens && floor.isLifted(item.ref)) 0f else 1f)
                .background(surface.back)
                .marked(item.inPlan == false)
                .border(1.dp, surface.line)
        ) {
            Tap(
                { floor.open(FloorPage.Person(item.by)) },
                Modifier.fillMaxWidth(),
                enabled = !still,
                says = "${item.name}, $kind, ${onTheFloor(item.at)}",
            ) {
                Box(Modifier.padding(horizontal = 14.dp, vertical = 11.dp)) {
                    Byline(item.name, item.photo, item.at, kind)
                }
            }
            if (opens) Tap(open, Modifier.fillMaxWidth(), says = spoken) { middle() }
            else Box(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }) { middle() }
            if (!still) {
                Hair()
                Row(
                    Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(end = 1.dp, bottom = 1.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val left = beside ?: if (opens) ({ share -> ReplyButton(item.replies, share, open) }) else null
                    if (left != null) {
                        left(Modifier.weight(1f))
                        Upright()
                    }
                    val given = if (item.mine) ", given" else ""
                    FillButton(
                        if (item.props == 0) "" else "${item.props}",
                        item.mine,
                        Modifier.weight(1f),
                        size = 16,
                        height = 48.dp,
                        edge = false,
                        wide = true,
                        symbol = Symbol.ThumbUp,
                        says = "Props, ${item.props}$given",
                    ) {
                        pit.work { floor.props(item.ref) }
                    }
                }
            }
        }
    }

/**
 * The trade in a post: its market, which way, whether it was in the plan, and the result. What wasn't said isn't shown.
 */
@Composable
private fun SharedTrade(item: FloorItem) {
    val fault = item.fault?.let { ", $it" }.orEmpty()
    val plan =
        when (item.inPlan) {
            true -> "In the plan"
            false -> "Not in the plan$fault"
            null -> ""
        }
    val sign = if ((item.result ?: 0) < 0) "−" else "+"
    val result = item.result?.let { if (it == 0L) "Even" else sign + abs(it).dollars }.orEmpty()
    TradeFace(
        item.symbol.orEmpty(),
        item.what ?: "A trade",
        plan,
        result,
        off = item.inPlan == false,
        Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
    )
}

@Composable
private fun ReplyButton(replies: Int, modifier: Modifier, open: () -> Unit) {
    val says = if (replies == 0) "Reply" else "Reply, ${if (replies == 1) "1 reply" else "$replies replies"}"
    Tap(open, modifier, says = says, align = Alignment.Center) {
        Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
            Picture(Symbol.Reply, 21.dp)
            if (replies > 0) Short("$replies", 16, weight = Bold)
        }
    }
}

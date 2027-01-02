package com.asheesh8.tradejournal.today

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.stacked

/** What was signed, as a slip: a name and an answer on each line, and one short bar for every answer. */
@Composable
fun Slip(
    title: String,
    time: String,
    rows: List<Pair<String, String>>,
    bars: Int,
    number: Int,
    open: (() -> Unit)? = null,
) {
    val look = LocalLook.current
    val body: @Composable () -> Unit = {
        On(look.onCard) {
            Column(Modifier.fillMaxWidth().background(look.card).border(1.dp, look.line)) {
                Row(
                    Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 9.dp, bottom = 8.dp),
                    Arrangement.spacedBy(10.dp),
                    Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) { Short(title, 17, weight = Bold) }
                    Ink(look.soft) { Short(time, 15) }
                    if (open != null) Chevron()
                }
                Box(Modifier.fillMaxWidth().height(2.dp).background(look.ink))
                Column(Modifier.padding(top = 5.dp, bottom = 7.dp)) {
                    for ((name, answer) in rows) {
                        if (stacked)
                            Column(Modifier.padding(horizontal = 14.dp, vertical = 5.dp)) {
                                Ink(look.soft) { Label(name, 15) }
                                Label(answer, 17, weight = Bold)
                            }
                        else
                            Row(
                                Modifier.padding(horizontal = 14.dp).heightIn(min = 29.dp),
                                Arrangement.spacedBy(8.dp),
                                Alignment.CenterVertically,
                            ) {
                                Ink(look.soft) { Box(Modifier.width(92.dp)) { Short(name, 15) } }
                                Label(answer, 17, Modifier.weight(1f), Bold)
                            }
                    }
                }
                // Where it would be torn off.
                Box(
                    Modifier.fillMaxWidth().height(13.dp).drawBehind {
                        val y = center.y
                        val round = 6.5.dp.toPx()
                        val edge = Stroke(1.dp.toPx())
                        drawLine(
                            look.panelLine,
                            Offset(round, y),
                            Offset(size.width - round, y),
                            2.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 2.dp.toPx())),
                        )
                        for (x in listOf(0f, size.width)) {
                            drawCircle(look.ground, round, Offset(x, y))
                            drawArc(
                                look.line,
                                if (x == 0f) -90f else 90f,
                                180f,
                                false,
                                Offset(x - round, y - round),
                                Size(round * 2, round * 2),
                                style = edge,
                            )
                        }
                    }
                )
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp).padding(bottom = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Canvas(Modifier.weight(1f).height(4.dp)) {
                        for (i in 0 until bars) drawRect(
                            look.ink,
                            Offset(i * 15.dp.toPx(), 0f),
                            Size(11.dp.toPx(), 3.5.dp.toPx()),
                        )
                    }
                    Ink(look.soft) { Short("Check-in no. $number", 14) }
                }
            }
        }
    }
    if (open == null) Box(Modifier.semantics(mergeDescendants = true) {}) { body() }
    else
        Tap(
            open,
            Modifier.fillMaxWidth(),
            says = "$title, $time. " + rows.joinToString(". ") { "${it.first}: ${it.second}" },
        ) {
            Box(Modifier.clearAndSetSemantics {}) { body() }
        }
}

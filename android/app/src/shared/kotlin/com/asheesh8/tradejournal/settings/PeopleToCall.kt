package com.asheesh8.tradejournal.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap

private class HelpLine(val name: String, val number: String, val whenToCall: String)

// Both lines are only in the US. Numbers checked 2027-01-01 at 988lifeline.org and ncpgambling.org.
// Check them again
// before launch.
private val helpLines =
    listOf(
        HelpLine("988", "988", "If you’re thinking about hurting yourself"),
        HelpLine("1-800-MY-RESET", "18006973738", "If trading has started to feel like gambling"),
    )

/** People to call or text, under any reply that isn't a critique. */
@Composable
fun PeopleToCall() {
    Group("Free, day and night, in the US")
    Block {
        helpLines.forEachIndexed { i, line ->
            if (i > 0) Hair()
            HelpLineRow(line)
        }
    }
}

/** A tap shows both ways to reach them, so nothing is dialed by accident. */
@Composable
private fun HelpLineRow(line: HelpLine) {
    val platform = LocalPlatform.current
    var isChoosing by rememberSaveable { mutableStateOf(false) }
    val title = "Call or text ${line.name}"
    Tap(
        { isChoosing = !isChoosing },
        Modifier.fillMaxWidth(),
        says = "$title. ${line.whenToCall}",
    ) {
        Row(Modifier.padding(14.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Label(title, 19, weight = Bold)
                Ink(LocalSurface.current.soft) { Label(line.whenToCall, 15) }
            }
            Picture(Symbol.Call, 20.dp)
        }
    }
    if (!isChoosing) return
    Box(Modifier.padding(start = 14.dp, end = 14.dp, bottom = 14.dp)) {
        Beside({ Button("Call", it) { platform.open("tel:${line.number}") } }) {
            Button("Text", it, outlined = true) { platform.open("sms:${line.number}") }
        }
    }
}

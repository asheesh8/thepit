package com.asheesh8.tradejournal.checkin

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.profile.SentenceUnder
import com.asheesh8.tradejournal.profile.lineWithWhy
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.shared.Filling
import com.asheesh8.tradejournal.shared.HOLD_HEIGHT
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.On
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.bottomSpace
import com.asheesh8.tradejournal.shared.page

@Composable
fun Signed(checkIn: CheckIn, done: () -> Unit) {
    val look = LocalLook.current
    Column(Modifier.fillMaxSize().background(look.paper).belowClock()) {
        TopBar("Signed ${checkIn.day.name}, ${LocalPlatform.current.time(checkIn.signedAt!!)}")
        SentenceUnder(
            lineWithWhy(),
            checkIn.sentence(paragraphs = true),
            42f,
            Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(top = 6.dp, bottom = 8.dp + 48.dp),
        )
        // The same height as the panel they held, so nothing moves and the words stay where they were signed.
        On(look.onPanel) {
            Column(
                Modifier.fillMaxWidth()
                    .background(look.panel)
                    .padding(bottom = bottomSpace())
                    .heightIn(min = HOLD_HEIGHT)
            ) {
                Filling(look.panelLine) { 1f }
                Main(
                    if (checkIn.notTrading) "Done" else "Start the day",
                    Modifier.page().padding(top = 9.dp, bottom = 3.dp),
                    onClick = done,
                )
            }
        }
    }
}

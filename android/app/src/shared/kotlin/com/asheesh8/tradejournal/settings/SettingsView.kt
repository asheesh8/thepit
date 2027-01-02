package com.asheesh8.tradejournal.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import kotlin.math.floor

/** Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere. */
object Links {
    /** Google Play needs a privacy policy link inside the app before it can be tested in public. */
    val privacy: String? = null
    /** Where a trader can write to the app's makers, such as a mailto link. */
    val contact: String? = null
}

@Composable
fun SettingsView() {
    val pit = LocalPit.current
    val sync = pit.sync
    BlocksPage("Settings") {
        Block {
            Detail("What can interrupt me", first = true, symbol = Symbol.Bell) { pit.open(Page.Interruptions) }
            val habit = pit.store.habit?.title ?: "Off"
            Detail("Extra check-in question", habit, symbol = Symbol.Dumbbell) { pit.open(Page.HabitChoice) }
            val rules = sync.website.rules
            if (rules.isNotEmpty()) Detail("My rules", "${rules.size}", symbol = Symbol.Plan) { pit.open(Page.Pinned) }
            if (sync.server != null) Detail("Pit Boss", symbol = Symbol.PitBoss) { pit.open(Page.BossSettings) }
        }
        Block {
            Detail("My account and data", first = true, symbol = Symbol.Person) { pit.open(Page.AccountAndData) }
            if (Links.privacy != null || Links.contact != null)
                Detail("Privacy and help", symbol = Symbol.Shield) { pit.open(Page.PrivacyAndHelp) }
            Detail("News and sessions", symbol = Symbol.Clock) { pit.open(Page.News) }
            Detail("Learn to journal", symbol = Symbol.School) { pit.open(Page.Learn) }
            if (pit.floor.service != null)
                Detail("Community Needs", symbol = Symbol.Idea) { pit.open(Page.CommunityNeeds) }
        }
        if (sync.isOn) SignOutBlock()
    }
}

/** No chevron, because it does something instead of opening something. */
@Composable
private fun SignOutBlock() {
    val pit = LocalPit.current
    var isLeaving by remember { mutableStateOf(false) }
    val signOut = {
        isLeaving = true
        pit.work {
            pit.sync.signOut()
            isLeaving = false
        }
    }
    Block {
        Tap(signOut, Modifier.fillMaxWidth().heightIn(min = 52.dp), enabled = !isLeaving) {
            val edges = Modifier.padding(horizontal = 14.dp, vertical = 8.dp)
            Row(edges, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Picture(Symbol.Leave)
                Label("Sign out", 18, weight = Regular)
            }
        }
    }
}

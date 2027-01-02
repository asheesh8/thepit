package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.profile.WhyAndBadgesRows
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.SettingsButton
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.fixed

/** My own page: how often I stuck to the plan, and the way to everything else of mine. */
@Composable
fun MeView() {
    val pit = LocalPit.current
    val floor = pit.floor
    val me = floor.me
    val isSignedIn = pit.sync.let { floor.service?.isOpen == true }
    LaunchedEffect(isSignedIn) { if (me == null) floor.enter() }
    Screen({ Behind { SettingsButton { pit.open(Page.Settings) } } }) {
        Ground {
            if (me != null) MyProfile(me)
            // Nobody is there to show, so the page doesn't pretend to be one.
            else if (pit.sync.server != null && !isSignedIn)
                Block { Detail("Sign in", first = true, symbol = Symbol.Person) { pit.open(Page.ThePitAccount) } }
            Block {
                if (me != null) Detail("My posts", first = true) { floor.open(FloorPage.MyPosts) }
                WhyAndBadgesRows(first = me == null)
            }
        }
    }
}

/** My face, which opens what I can change, and the one large number. */
@Composable
private fun MyProfile(me: FloorMe) {
    val floor = LocalPit.current.floor
    var person by remember { mutableStateOf<FloorPerson?>(null) }
    var following by remember { mutableStateOf(0) }
    val isInFront = floor.top == null
    LaunchedEffect(me, isInFront) {
        if (isInFront)
            tryQuietly {
                following = floor.service?.following() ?: 0
                person = floor.service?.person(me.id)
            }
    }
    val followers = person?.let { "${(it.followers ?: 0).of("follower")}, $following following" }.orEmpty()
    Block {
        Tap(
            { floor.open(FloorPage.Edit) },
            Modifier.fillMaxWidth(),
            says = "${me.name}. $followers. Edit my page",
        ) {
            Row(Modifier.padding(end = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Who(me.name, me.photo, followers) }
                Chevron()
            }
        }
        person?.let {
            Hair()
            MyPlanCount(it)
        }
    }
}

/** Profit isn't here. */
@Composable
private fun MyPlanCount(person: FloorPerson) =
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 18.dp)) {
        val judged = person.judged ?: 0
        if (judged == 0) {
            OneLine("No shared trades yet", 28.dp.fixed)
            val why = "Share one from my log, and this counts how often I stuck to the plan."
            Label(why, 18, Modifier.padding(top = 6.dp), weight = Regular)
            return@Column
        }
        val trades = if (judged == 1) "shared trade" else "shared trades"
        OneLine("${person.planned ?: 0} of $judged", 60.dp.fixed, tracking = -0.045f)
        Label("$trades stuck to the plan", 18, Modifier.padding(top = 4.dp), weight = Regular)
    }

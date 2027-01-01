package com.asheesh8.tradejournal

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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.FloorMe
import com.asheesh8.tradejournal.rules.FloorPerson
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import kotlinx.coroutines.CancellationException

/** Who I am here. How often I stuck to the plan comes first, and profit isn't on it. */
@Composable
fun MeView() {
    val pit = LocalPit.current
    val floor = pit.floor
    val me = floor.me
    val isSignedIn = pit.sync.let { floor.home?.isOpen == true }
    LaunchedEffect(isSignedIn) { if (me == null) floor.enter() }
    var asOthersSeeMe by remember { mutableStateOf<FloorPerson?>(null) }
    var following by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(me, floor.top) {
        if (me == null || floor.top != null) return@LaunchedEffect
        try {
            asOthersSeeMe = floor.home?.person(me.id)
            following = floor.home?.following()
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: Exception) {
            // Only numbers to look at. The page is whole without them, and the next visit asks again.
        }
    }
    var choosing by rememberSaveable { mutableStateOf(false) }
    Screen(
        top = {
            Behind { SettingsButton { pit.open(Page.Settings) } }
            LocalPlatform.current.Back(choosing) { choosing = false }
        },
        panel = {
            if (choosing && me != null)
                Options(
                    "Edit my page" to
                        {
                            choosing = false
                            floor.open(FloorPage.Edit)
                        },
                    "See it as others do" to
                        {
                            choosing = false
                            seeMyPosts(floor, me)
                        },
                    close = { choosing = false },
                )
        },
    ) {
        Ground {
            if (me != null) {
                val person = asOthersSeeMe
                Block {
                    val followers = person?.let { "${(it.followers ?: 0).of("follower")}, ${following ?: 0} following" }
                    Tap(
                        { choosing = true },
                        Modifier.fillMaxWidth(),
                        says = "${me.name}. ${followers.orEmpty()}. Change my page",
                    ) {
                        Row(Modifier.padding(end = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.weight(1f)) { Who(me.name, me.photo, followers.orEmpty()) }
                            Chevron()
                        }
                    }
                    if (person != null) {
                        Hair()
                        StuckToThePlan(person.planned ?: 0, person.judged ?: 0, "shared trades stuck to the plan")
                    }
                }
                Block { Detail("My posts", first = true) { seeMyPosts(floor, me) } }
            } else {
                val trades = pit.ledger.book.trades
                Block { StuckToThePlan(trades.count { it.inPlan }, trades.size, "trades stuck to the plan") }
                if (floor.home != null && !isSignedIn)
                    Block {
                        Words(
                            listOf(
                                mine("I’m not signed in."),
                                app("The journal works without it. The Floor and chats need it."),
                            ),
                            18,
                            Modifier.padding(14.dp),
                        )
                        Foot("Sign in") { pit.show(Tab.floor) }
                    }
            }
        }
    }
}

private fun seeMyPosts(floor: Floor, me: FloorMe) {
    floor.people[me.id] = me.name
    floor.open(FloorPage.Person(me.id))
}

@Composable
private fun StuckToThePlan(kept: Int, all: Int, what: String) =
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 18.dp)) {
        if (all == 0) return@Column Words(listOf(app("How often I stuck to the plan goes here.")), 18)
        OneLine("$kept of $all", 60.dp.fixed, tracking = -0.045f)
        Label(what, 18, Modifier.padding(top = 4.dp), weight = Regular)
    }

package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Check
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ends
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Scrolling
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Told
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.fixed
import java.util.Locale

private enum class PartOfMe {
    Name,
    Markets,
    Bio,
}

/** The website's list. */
private val allMarkets = listOf("equities", "futures", "forex", "crypto", "options")

private const val SHORTEST_NAME = 3
private const val PHOTO_SIDE = 512

/** What others read about me. Each row opens its own question, asked under the sentence it changes. */
@Composable
fun EditMyPage() {
    val pit = LocalPit.current
    val me = pit.floor.me ?: return
    var part by rememberSaveable { mutableStateOf<PartOfMe?>(null) }
    /** The page as it would be, with what is typed so far. */
    var name by rememberSaveable(me) { mutableStateOf(me.name) }
    var markets by rememberSaveable(me) { mutableStateOf(me.markets) }
    var bio by rememberSaveable(me) { mutableStateOf(me.bio) }
    var isSaving by remember { mutableStateOf(false) }
    val new =
        me.copy(
            name = name.asUsername,
            markets = allMarkets.filter(markets::contains),
            bio = bio.trim(),
        )
    val close = {
        name = me.name
        markets = me.markets
        bio = me.bio
        part = null
    }
    val save = {
        isSaving = true
        pit.work {
            if (pit.floor.save(new)) part = null
            isSaving = false
        }
    }
    val open = part ?: return AllOfMe(me) { part = it }
    LocalPlatform.current.Back(true, close)
    val panel: @Composable ColumnScope.() -> Unit = {
        when (open) {
            PartOfMe.Name -> NameQuestion(name) { name = it }
            PartOfMe.Markets -> MarketsQuestion(markets) { markets = it }
            PartOfMe.Bio -> Typing("How I trade, in a line or two", bio, 160) { bio = it }
        }
        Row(Modifier.padding(vertical = 10.dp), Arrangement.spacedBy(20.dp)) {
            Plain("Cancel", onClick = close)
            Button(
                "Keep it",
                enabled = new.name.length >= SHORTEST_NAME && !isSaving,
                onClick = save,
            )
        }
    }
    Opened({ BackBar("Edit my page", close) }, { FloorTray(tabs = false, content = panel) }) {
        Scrolling(18) { Words(sentenceAbout(new), 40) }
    }
}

/** What the website accepts in a username. */
private val String.asUsername
    get() = lowercase(Locale.ROOT).filter { it in 'a'..'z' || it in '0'..'9' || it == '_' }

private fun sentenceAbout(me: FloorMe): List<Phrase> {
    val name = if (me.name.isEmpty()) "…" else "${me.name}."
    val markets = if (me.markets.isEmpty()) "something I haven’t said." else "${me.markets.listed()}."
    val start = listOf(app("I’m"), mine(name), app("I trade"), mine(markets))
    return if (me.bio.isEmpty()) start else start + mine(me.bio)
}

// All the rows

@Composable
private fun AllOfMe(me: FloorMe, change: (PartOfMe) -> Unit) {
    val floor = LocalPit.current.floor
    val top: @Composable () -> Unit = {
        Column {
            FloorTop()
            Box(Modifier.settles(0.dp)) { Heading("Edit my page") }
        }
    }
    Opened(top, { FloorTray() }) {
        Ground(Modifier.settles()) {
            Block {
                PhotoRow(me)
                Detail("My name", me.name) { change(PartOfMe.Name) }
                Detail("What I trade", marketsSaid(me.markets)) { change(PartOfMe.Markets) }
                // A bio can be two lines long, so it goes under its name instead of beside it.
                if (me.bio.isEmpty()) Detail("About me", "Nothing yet") { change(PartOfMe.Bio) }
                else Told("About me", me.bio, weight = Regular) { change(PartOfMe.Bio) }
            }
            Block {
                Detail("What shaped me", first = true) {
                    floor.open(FloorPage.ResourceLinks(me.id, me.name))
                }
                Detail("See it as others do") {
                    floor.people[me.id] = me.name
                    floor.open(FloorPage.Person(me.id))
                }
            }
        }
    }
}

private fun marketsSaid(markets: List<String>) =
    when (markets.size) {
        0 -> "Not said"
        1,
        2 -> markets.listed()
        else -> "${markets.size} markets"
    }

@Composable
private fun PhotoRow(me: FloorMe) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    var isSending by remember { mutableStateOf(false) }
    fun send(photo: ByteArray?) {
        if (photo == null) {
            pit.floor.problem = UNREADABLE
            return
        }
        isSending = true
        pit.work {
            pit.floor.save(photo)
            isSending = false
        }
    }
    val label = if (isSending) "Sending my photo" else "My photo"
    val pick = { platform.pickPicture(PHOTO_SIDE, ::send) }
    Tap(pick, Modifier.fillMaxWidth().heightIn(min = 64.dp), says = label, enabled = !isSending) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp),
            Arrangement.spacedBy(10.dp),
            Alignment.CenterVertically,
        ) {
            Label(label, 18, Modifier.weight(1f), weight = Regular)
            Photo(me.name, me.photo, 44.dp)
            Chevron()
        }
    }
}

// One question

@Composable
private fun NameQuestion(name: String, write: (String) -> Unit) {
    Typing("My name", name, 30, name = true, set = write)
    Label(
        "Small letters, numbers and _. It changes on the website too.",
        15,
        Modifier.padding(top = 8.dp),
    )
}

@Composable
private fun MarketsQuestion(chosen: List<String>, choose: (List<String>) -> Unit) {
    for (market in allMarkets) {
        val isChosen = market in chosen
        val toggle = { choose(if (isChosen) chosen - market else chosen + market) }
        Tap(toggle, Modifier.fillMaxWidth().heightIn(min = 52.dp), chosen = isChosen) {
            Ends {
                OneLine(market, 32.dp.fixed, weight = if (isChosen) Bold else Regular)
                if (isChosen) Check()
            }
        }
        Hair()
    }
}

package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.liesUnderCallPicture
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.profile.PersonDetailsBlock
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Foot
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Upright
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.page
import kotlin.math.floor

/** A trader: how often they stuck to their plan, and what they shared. Profit isn't here. */
@Composable
fun PersonPage(id: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    var found by remember { mutableStateOf<FloorPerson?>(null) }
    var refs by remember { mutableStateOf<List<FloorItem.Ref>?>(null) }
    var gone by remember { mutableStateOf(false) }
    var asking by rememberSaveable { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    val me = id == floor.me?.id
    val here = floor.top == FloorPage.Person(id)
    LaunchedEffect(here) {
        if (here)
            floor.attempt {
                val service = floor.service ?: return@attempt
                val person = service.person(id)
                val items = service.feed(of = id)
                floor.keep(items)
                person?.let { floor.people[id] = it.name }
                found = person
                gone = person == null
                refs = items.map { it.ref }
                if (person?.blocked == true) floor.loadChats()
            }
    }
    LaunchedEffect(id) { tryQuietly { floor.profileDetails.load(id) } }
    fun act(work: suspend (FloorService) -> Unit, change: (FloorPerson) -> FloorPerson) {
        if (working) return
        working = true
        pit.work {
            if (floor.attempt { floor.service?.let { work(it) } }) found = found?.let(change)
            working = false
        }
    }
    LocalPlatform.current.Back(asking) { asking = false }
    val person = found
    Opened(
        {
            Column {
                FloorTop(if (person == null || person.blocked || me) null else ({ asking = !asking }))
                if (me) Box(Modifier.settles(0.dp)) { Heading("How others see my page") }
            }
        },
        {
            FloorTray {
                if (asking && person != null) {
                    Label(
                        "After a block, neither of us sees what the other writes. They aren’t told. We both stay in the groups we share until one of us leaves.",
                        16,
                        Modifier.padding(bottom = 8.dp),
                    )
                    Options(
                        "Report ${person.name}" to
                            {
                                asking = false
                                floor.open(FloorPage.Report(Reported(person)))
                            },
                        "Block ${person.name}" to
                            {
                                asking = false
                                act({
                                    it.block(id, true)
                                    floor.drop(id)
                                    floor.loadChats()
                                }) {
                                    it.copy(blocked = true, following = false, followsMe = false)
                                }
                            },
                        close = { asking = false },
                    )
                }
            }
        },
    ) {
        LazyColumn(
            Modifier.fillMaxSize().settles().background(LocalLook.current.ground).liesUnderCallPicture(),
            contentPadding = PaddingValues(top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (gone)
                item { Words(listOf(app("There’s"), mine("nobody here"), app("any more.")), 50, Modifier.page(20.dp)) }
            if (person != null)
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Block(Modifier.padding(horizontal = blockEdge)) {
                            Who(
                                person.name,
                                person.photo,
                                if (person.blocked) "Blocked. We don’t see each other."
                                else
                                    listOf(
                                            about(person.bio, person.markets),
                                            "${(person.followers ?: 0).of("follower")}.",
                                        )
                                        .filter { it.isNotEmpty() }
                                        .joinToString(" "),
                            )
                            if (person.blocked)
                                Foot("Unblock ${person.name}") {
                                    act({ it.block(id, false) }) { it.copy(blocked = false) }
                                }
                            else {
                                val judged = person.judged ?: 0
                                if (judged > 0) {
                                    Hair()
                                    Words(
                                        listOf(mine("${person.planned ?: 0} of $judged"), app("stuck to the plan")),
                                        18,
                                        Modifier.padding(horizontal = 14.dp, vertical = 13.dp),
                                    )
                                }
                                if (!me) {
                                    Hair()
                                    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                                        // Filled while it is the thing to do.
                                        FillButton(
                                            if (person.following) "Following"
                                            else if (person.followsMe) "Follow back" else "Follow",
                                            !person.following,
                                            Modifier.weight(1f),
                                            size = 16,
                                            height = 48.dp,
                                            edge = false,
                                            wide = true,
                                            chosen = person.following,
                                        ) {
                                            val on = !person.following
                                            act({ it.follow(id, on) }) {
                                                it.copy(
                                                    following = on,
                                                    followers = (it.followers ?: 0) + if (on) 1 else -1,
                                                )
                                            }
                                        }
                                        Upright()
                                        Tap(
                                            {
                                                pit.work {
                                                    floor.attempt {
                                                        floor.service?.chatWith(id)?.let {
                                                            floor.loadChats()
                                                            floor.open(FloorPage.Chat(it))
                                                        }
                                                    }
                                                }
                                            },
                                            Modifier.weight(1f).alpha(if (person.canWrite) 1f else 0.5f),
                                            enabled = person.canWrite,
                                            align = Alignment.Center,
                                        ) {
                                            Row(
                                                horizontalArrangement = Arrangement.spacedBy(7.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Picture(Symbol.Reply, 21.dp)
                                                Short("Message", 16, weight = Bold)
                                            }
                                        }
                                    }
                                    if (!person.canWrite) {
                                        Hair()
                                        Ink(LocalSurface.current.soft) {
                                            Label(
                                                closed(person),
                                                15,
                                                Modifier.padding(horizontal = 14.dp, vertical = 9.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        if (!person.blocked) {
                            PersonDetailsBlock(person)
                            StrategiesOfPerson(id, person.name)
                        }
                    }
                }
            if (person?.blocked == true) {
                // A block doesn't end a group, and they could still be on a call in it.
                items(floor.groups(id), { it.id }) { chat ->
                    Block(Modifier.padding(horizontal = blockEdge)) {
                        Words(listOf(app("We’re both still in"), mine("${chat.name}.")), 18, Modifier.padding(14.dp))
                        Foot(if (chat.mine) "Take them out" else "Leave it") { pit.work { floor.part(chat, id) } }
                    }
                }
            } else if (!refs.isNullOrEmpty()) {
                item { Group("Posts", modifier = Modifier.padding(horizontal = blockEdge)) }
                items(refs.orEmpty(), { "${it.kind} ${it.id}" }) { ref -> floor.items[ref]?.let { FloorRow(it) } }
            }
        }
    }
}

/** Why they can't be written to, and what would change that. */
private fun closed(person: FloorPerson) =
    when {
        person.following -> "${person.name} doesn’t follow me back yet. Once they do, we can chat."
        person.followsMe -> "${person.name} follows me. Once I follow back, we can chat."
        else -> "Once we both follow each other, we can chat."
    }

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
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.calls.liesUnderCallPicture
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.data.floor.FloorChat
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

/** One trader as the server knows them, and what I do about them. */
private class PersonModel(private val pit: Pit, val id: String) {
    private val floor = pit.floor
    var person by mutableStateOf<FloorPerson?>(null)
        private set

    /** What they shared, newest first. */
    var shared by mutableStateOf<List<FloorItem.Ref>>(emptyList())
        private set

    var isGone by mutableStateOf(false)
        private set

    private var isWorking = false

    suspend fun load() {
        floor.attempt {
            val service = floor.service ?: return@attempt
            val found = service.person(id)
            val items = service.feed(of = id)
            floor.keep(items)
            found?.let { floor.people[id] = it.name }
            person = found
            isGone = found == null
            shared = items.map { it.ref }
            if (found?.blocked == true) floor.loadChats()
        }
    }

    fun follow(isOn: Boolean) =
        act({ it.follow(id, isOn) }) {
            it.copy(following = isOn, followers = (it.followers ?: 0) + if (isOn) 1 else -1)
        }

    fun block() =
        act({
            it.block(id, true)
            floor.drop(id)
            floor.loadChats()
        }) {
            it.copy(blocked = true, following = false, followsMe = false)
        }

    fun unblock() = act({ it.block(id, false) }) { it.copy(blocked = false) }

    fun openChat() = pit.work {
        floor.attempt {
            val chat = floor.service?.chatWith(id) ?: return@attempt
            floor.loadChats()
            floor.open(FloorPage.Chat(chat))
        }
    }

    /** One thing at a time. The page follows once the server has it. */
    private fun act(work: suspend (FloorService) -> Unit, change: (FloorPerson) -> FloorPerson) {
        if (isWorking) return
        isWorking = true
        pit.work {
            if (floor.attempt { floor.service?.let { work(it) } }) person = person?.let(change)
            isWorking = false
        }
    }
}

/** A trader: how often they stuck to their plan, and what they shared. Profit isn't here. */
@Composable
fun PersonPage(id: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val model = remember { PersonModel(pit, id) }
    var asking by rememberSaveable { mutableStateOf(false) }
    val isMe = id == floor.me?.id
    val isHere = floor.top == FloorPage.Person(id)
    LaunchedEffect(isHere) { if (isHere) model.load() }
    LaunchedEffect(id) { tryQuietly { floor.profileDetails.load(id) } }
    LocalPlatform.current.Back(asking) { asking = false }
    val person = model.person
    Opened(
        {
            Column {
                FloorTop(if (person == null || person.blocked || isMe) null else ({ asking = !asking }))
                if (isMe) Box(Modifier.settles(0.dp)) { Heading("How others see my page") }
            }
        },
        { FloorTray { if (asking && person != null) ReportOrBlock(person, model) { asking = false } } },
    ) {
        LazyColumn(
            Modifier.fillMaxSize().settles().background(LocalLook.current.ground).liesUnderCallPicture(),
            contentPadding = PaddingValues(top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (model.isGone)
                item { Words(listOf(app("There’s"), mine("nobody here"), app("any more.")), 50, Modifier.page(20.dp)) }
            if (person != null) item { AboutPerson(person, model, isMe) }
            if (person?.blocked == true) items(floor.groups(id), { it.id }) { chat -> SharedGroup(chat, id) }
            else if (model.shared.isNotEmpty()) {
                item { Group("Posts", modifier = Modifier.padding(horizontal = blockEdge)) }
                items(model.shared, { "${it.kind} ${it.id}" }) { ref -> floor.items[ref]?.let { FloorRow(it) } }
            }
        }
    }
}

@Composable
private fun ReportOrBlock(person: FloorPerson, model: PersonModel, close: () -> Unit) {
    val floor = LocalPit.current.floor
    Label(
        "After a block, neither of us sees what the other writes. They aren’t told. We both stay in the groups we share until one of us leaves.",
        16,
        Modifier.padding(bottom = 8.dp),
    )
    Options(
        "Report ${person.name}" to
            {
                close()
                floor.open(FloorPage.Report(Reported(person)))
            },
        "Block ${person.name}" to
            {
                close()
                model.block()
            },
        close = close,
    )
}

@Composable
private fun AboutPerson(person: FloorPerson, model: PersonModel, isMe: Boolean) =
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Block(Modifier.padding(horizontal = blockEdge)) {
            Who(
                person.name,
                person.photo,
                if (person.blocked) "Blocked. We don’t see each other." else describe(person),
            )
            if (person.blocked) Foot("Unblock ${person.name}", model::unblock)
            else {
                HowTheyStuckToThePlan(person)
                if (!isMe) FollowAndMessage(person, model)
            }
        }
        if (!person.blocked) {
            PersonDetailsBlock(person)
            StrategiesOfPerson(model.id, person.name)
        }
    }

private fun describe(person: FloorPerson): String {
    val followers = (person.followers ?: 0).of("follower")
    return "${about(person.bio, person.markets)} $followers.".trim()
}

@Composable
private fun HowTheyStuckToThePlan(person: FloorPerson) {
    val judged = person.judged ?: 0
    if (judged == 0) return
    Hair()
    Words(
        listOf(mine("${person.planned ?: 0} of $judged"), app("stuck to the plan")),
        18,
        Modifier.padding(horizontal = 14.dp, vertical = 13.dp),
    )
}

@Composable
private fun FollowAndMessage(person: FloorPerson, model: PersonModel) {
    Hair()
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
        // Filled while it is the thing to do.
        FillButton(
            if (person.following) "Following" else if (person.followsMe) "Follow back" else "Follow",
            !person.following,
            Modifier.weight(1f),
            size = 16,
            height = 48.dp,
            edge = false,
            wide = true,
            chosen = person.following,
        ) {
            model.follow(!person.following)
        }
        Upright()
        MessageButton(person.canWrite, Modifier.weight(1f), model::openChat)
    }
    if (person.canWrite) return
    Hair()
    Ink(LocalSurface.current.soft) {
        Label(whyClosed(person), 15, Modifier.padding(horizontal = 14.dp, vertical = 9.dp))
    }
}

@Composable
private fun MessageButton(isOpen: Boolean, modifier: Modifier, open: () -> Unit) =
    Tap(open, modifier.alpha(if (isOpen) 1f else 0.5f), enabled = isOpen, align = Alignment.Center) {
        Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
            Picture(Symbol.Reply, 21.dp)
            Short("Message", 16, weight = Bold)
        }
    }

/** A block doesn't end a group, and they could still be on a call in it. */
@Composable
private fun SharedGroup(chat: FloorChat, id: String) {
    val pit = LocalPit.current
    Block(Modifier.padding(horizontal = blockEdge)) {
        Words(listOf(app("We’re both still in"), mine("${chat.name}.")), 18, Modifier.padding(14.dp))
        Foot(if (chat.mine) "Take them out" else "Leave it") { pit.work { pit.floor.part(chat, id) } }
    }
}

/** Why they can't be written to, and what would change that. */
private fun whyClosed(person: FloorPerson) =
    when {
        person.following -> "${person.name} doesn’t follow me back yet. Once they do, we can chat."
        person.followsMe -> "${person.name} follows me. Once I follow back, we can chat."
        else -> "Once we both follow each other, we can chat."
    }

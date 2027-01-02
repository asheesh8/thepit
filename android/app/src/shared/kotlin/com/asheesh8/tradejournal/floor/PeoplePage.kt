package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.calls.liesUnderCallPicture
import com.asheesh8.tradejournal.calls.spaceUnderCallPicture
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Group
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
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style
import kotlin.math.floor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** One person in a list, and the button for them. */
@Composable
fun PersonLine(person: FloorPerson, first: Boolean, button: String, on: Boolean, action: () -> Unit) {
    val floor = LocalPit.current.floor
    if (!first) Hair()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 70.dp).padding(end = 14.dp),
        Arrangement.spacedBy(10.dp),
        Alignment.CenterVertically,
    ) {
        Tap(
            {
                floor.people[person.id] = person.name
                floor.open(FloorPage.Person(person.id))
            },
            Modifier.weight(1f).heightIn(min = 70.dp),
            says = person.name,
        ) {
            Row(Modifier.padding(start = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Photo(person.name, person.photo, 44.dp)
                Column {
                    Short(person.name, 18, weight = Bold)
                    val about = person.bio.ifEmpty { if (person.followsMe) "Follows me" else "" }
                    if (about.isNotEmpty()) Ink(LocalSurface.current.soft) { Label(about, 15, lines = 1) }
                }
            }
        }
        FillButton(button, on, size = 16, height = 40.dp, action = action)
    }
}

/** Finding someone. The search is at the top, where people look for it. */
@Composable
fun PeoplePage() {
    val pit = LocalPit.current
    val floor = pit.floor
    val look = LocalLook.current
    var search by rememberSaveable { mutableStateOf("") }
    var people by remember { mutableStateOf<List<FloorPerson>?>(null) }
    val here = floor.top == FloorPage.People
    LaunchedEffect(search, here) {
        // Waits for a pause in the typing.
        if (people != null) withContext(Dispatchers.Default) { delay(250) }
        if (here) floor.attempt { people = floor.service?.people(search.trim()) }
    }
    Opened(
        {
            Column {
                FloorTop()
                On(look.onCard) {
                    Row(
                        Modifier.settles(0.dp)
                            .padding(horizontal = blockEdge)
                            .padding(bottom = 12.dp)
                            .fillMaxWidth()
                            .background(look.card)
                            .border(1.5.dp, look.ink)
                            .padding(start = 14.dp),
                        Arrangement.spacedBy(12.dp),
                        Alignment.CenterVertically,
                    ) {
                        Ink(look.soft) { Picture(Symbol.Find) }
                        Input("Find someone by name", search, Modifier.weight(1f), 40) { search = it }
                    }
                }
            }
        },
        { FloorTray() },
    ) {
        LazyColumn(
            Modifier.fillMaxSize().settles().background(look.ground).liesUnderCallPicture(),
            contentPadding = PaddingValues(top = 12.dp, bottom = 20.dp + spaceUnderCallPicture),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val all = people ?: return@LazyColumn
            if (all.isEmpty())
                item {
                    Words(
                        if (search.isBlank()) listOf(app("Nobody else is here"), mine("yet."))
                        else listOf(app("Nobody is called"), mine("${search.trim()}.")),
                        34,
                        Modifier.page(20.dp),
                    )
                }
            val (known, new) = all.partition { it.following }
            for ((name, some) in listOf("People I don’t follow" to new, "People I follow" to known)) if (
                some.isNotEmpty()
            )
                item(name) {
                    Column(Modifier.padding(horizontal = blockEdge), Arrangement.spacedBy(8.dp)) {
                        Group(name)
                        Block {
                            some.forEachIndexed { i, person ->
                                PersonLine(
                                    person,
                                    i == 0,
                                    if (person.following) "Following" else "Follow",
                                    person.following,
                                ) {
                                    pit.work { floor.follow(person) { change -> people = people?.let(change) } }
                                }
                            }
                        }
                    }
                }
        }
    }
}

/** One line to type on, in a box. */
@Composable
fun Input(
    label: String,
    text: String,
    modifier: Modifier = Modifier,
    limit: Int,
    lines: Int = 1,
    sentence: Boolean = false,
    set: (String) -> Unit,
) =
    BasicTextField(
        text,
        { set(it.take(limit)) },
        modifier.semantics { contentDescription = label },
        textStyle = style(19.sp, Regular),
        singleLine = lines == 1,
        maxLines = lines,
        cursorBrush = SolidColor(LocalSurface.current.mark),
        keyboardOptions =
            KeyboardOptions(
                if (sentence) KeyboardCapitalization.Sentences else KeyboardCapitalization.None,
                autoCorrect = sentence,
            ),
        decorationBox = { typed ->
            Box(Modifier.heightIn(min = 50.dp).padding(vertical = 8.dp), Alignment.CenterStart) {
                if (text.isEmpty()) Ink(LocalSurface.current.soft) { Label(label, 19, weight = Regular, lines = 1) }
                typed()
            }
        },
    )

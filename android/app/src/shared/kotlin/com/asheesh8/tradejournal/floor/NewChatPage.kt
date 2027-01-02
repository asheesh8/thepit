package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.Relation
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Check
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.fixed
import kotlin.math.floor

/** One person is a chat. More is a group with a name. */
@Composable
fun NewChatPage() {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var people by remember { mutableStateOf<List<FloorPerson>?>(null) }
    var chosen by remember { mutableStateOf(emptyList<FloorPerson>()) }
    var naming by remember { mutableStateOf(false) }
    var title by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { floor.attempt { people = floor.service?.people(relation = Relation.Mutual) } }
    fun start() {
        val first = chosen.firstOrNull() ?: return
        working = true
        pit.work {
            floor.attempt {
                val service = floor.service ?: return@attempt
                val chat =
                    if (chosen.size > 1) service.group(title.trim(), chosen.map { it.id })
                    else service.chatWith(first.id)
                floor.loadChats()
                leave()
                floor.open(FloorPage.Chat(chat))
            }
            working = false
        }
    }
    val phrases =
        if (naming) listOf(app("We’re"), if (title.isBlank()) blank else mine(title.trim().ended))
        else listOf(app("I’m talking to"), if (chosen.isEmpty()) blank else mine("${chosen.map { it.name }.listed()}."))
    Box(Modifier.settles(0.dp)) {
        Asking("New chat", phrases, 72, leave, if (naming) ({ naming = false }) else null) {
            if (naming)
                Tray("What’s the group called?") {
                    Typing("The group’s name", title, 40) { title = it }
                    Button(
                        "Open the group",
                        Modifier.padding(vertical = 12.dp),
                        enabled = title.isNotBlank() && !working,
                        onClick = ::start,
                    )
                }
            else
                Tray(
                    if (people?.isEmpty() == true) "Nobody yet. Chats open when two people follow each other."
                    else "People I follow who follow me back."
                ) {
                    Many(290) {
                        for (person in people.orEmpty()) {
                            val on = person in chosen
                            Tap(
                                { chosen = if (on) chosen - person else chosen + person },
                                Modifier.fillMaxWidth().heightIn(min = 58.dp),
                                says = person.name,
                                chosen = on,
                            ) {
                                Row(
                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Photo(person.name, person.photo, 40.dp)
                                    Box(Modifier.weight(1f)) {
                                        OneLine(person.name, 28.dp.fixed, weight = if (on) Bold else Regular)
                                    }
                                    if (on) Check()
                                }
                            }
                            Hair()
                        }
                    }
                    if (people?.isEmpty() == true)
                        Button("Find someone", Modifier.padding(vertical = 12.dp)) {
                            leave()
                            floor.open(FloorPage.People)
                        }
                    else
                        Button(
                            if (chosen.size > 1) "Name the group"
                            else chosen.firstOrNull()?.let { "Write to ${it.name}" } ?: "Who with?",
                            Modifier.padding(vertical = 12.dp),
                            enabled = chosen.isNotEmpty() && !working,
                        ) {
                            if (chosen.size > 1) naming = true else start()
                        }
                }
        }
    }
}

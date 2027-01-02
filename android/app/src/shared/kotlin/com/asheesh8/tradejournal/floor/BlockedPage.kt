package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.Relation
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Said
import kotlin.math.floor

@Composable
fun BlockedPage() {
    val pit = LocalPit.current
    val floor = pit.floor
    var people by remember { mutableStateOf<List<FloorPerson>?>(null) }
    val here = floor.top == null
    LaunchedEffect(here) { if (here) floor.attempt { people = floor.service?.people(relation = Relation.Blocked) } }
    Opened(
        {
            Column {
                Behind()
                Heading("People I blocked")
            }
        },
        { FloorTray() },
    ) {
        Ground {
            val all = people
            if (all != null)
                Block {
                    if (all.isEmpty()) Said("I haven’t blocked anyone.")
                    all.forEachIndexed { i, person ->
                        PersonLine(person, i == 0, "Unblock", false) {
                            pit.work {
                                if (floor.attempt { floor.service?.block(person.id, false) })
                                    people = people?.minus(person)
                            }
                        }
                    }
                }
        }
    }
}

package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.ReportReason
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.SentenceView
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.belowClock
import com.asheesh8.tradejournal.shared.page
import kotlin.math.floor

/** Reporting. It leaves this trader's screen at once, and goes to the people who run the app. */
@Composable
fun ReportPage(what: Reported) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val name = LocalPlatform.current.appName
    var sent by rememberSaveable { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    fun work(job: suspend () -> Unit) {
        if (!working) {
            working = true
            pit.work {
                job()
                working = false
            }
        }
    }
    /** What was reported is gone for this trader, so its own page goes too. */
    fun done() {
        floor.path.removeAll {
            (it.page as? FloorPage.Item)?.ref?.id == what.id || it.page == FloorPage.Request(what.id)
        }
        leave()
    }
    Box(Modifier.settles(0.dp)) {
        if (sent) {
            LocalPlatform.current.Back(true, ::done)
            Column(Modifier.fillMaxSize().belowClock()) {
                TopBar("Report") { Small("Done", onClick = ::done) }
                SentenceView(
                    listOf(
                        app("Thanks. It went to the people who run"),
                        mine("$name."),
                        app("They answer within a day."),
                    ),
                    60f,
                    Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
                    scrolls = true,
                )
                Tray("After a block, neither of us sees what the other writes. They aren’t told.") {
                    Button("Block ${what.name} too", Modifier.padding(top = 8.dp), enabled = !working) {
                        work {
                            if (floor.attempt { floor.service?.block(what.by, true) }) {
                                floor.drop(what.by)
                                floor.loadChats()
                                done()
                                if (floor.groups(what.by).isNotEmpty()) {
                                    floor.people[what.by] = what.name
                                    floor.open(FloorPage.Person(what.by))
                                }
                            }
                        }
                    }
                    Plain("That’s enough", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = ::done)
                }
            }
        } else
            Asking(
                "Report",
                if (what.kind == "person") listOf(mine(what.name), app("is"), blank)
                else listOf(mine(what.name), app("wrote something that’s"), blank),
                60,
                leave,
            ) {
                Tray("They aren’t told who reported it.") {
                    for (reason in ReportReason.entries) Answer(reason.label, 32, 56) {
                        work {
                            if (floor.attempt { floor.service?.report(what, reason) }) {
                                if (what.kind == "trade" || what.kind == "post")
                                    floor.drop(
                                        FloorItem.Ref(FloorItem.Kind.entries.first { it.key == what.kind }, what.id)
                                    )
                                sent = true
                            }
                        }
                    }
                }
            }
    }
}

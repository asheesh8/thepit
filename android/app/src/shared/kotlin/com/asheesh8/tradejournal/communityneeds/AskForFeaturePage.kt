package com.asheesh8.tradejournal.communityneeds

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FeatureRequest
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.LocalLeave
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.floor.settles
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Question
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.WritingPage

private val whatIsNeeded = Question("I need", "to filter my log", FeatureRequest.LONGEST_TITLE)
private val whyItHelps = Question("It would help me because", "I trade London", FeatureRequest.LONGEST_REASON)

/** Asking for something, in two short steps: what it is, and why it would help. */
@Composable
fun AskForFeaturePage() {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var title by rememberSaveable { mutableStateOf("") }
    var reason by rememberSaveable { mutableStateOf("") }
    var isAskingWhy by rememberSaveable { mutableStateOf(false) }
    var isSending by remember { mutableStateOf(false) }
    fun send() {
        isSending = true
        pit.work {
            if (floor.attempt { floor.communityNeeds.ask(title.trim(), reason.trim()) }) leave()
            isSending = false
        }
    }
    Box(Modifier.settles(0.dp)) {
        key(isAskingWhy) {
            if (!isAskingWhy)
                WritingPage("Ask for something", whatIsNeeded, title, { title = it }, leave) {
                    AlreadyAsked(title)
                    Main("Next", Modifier.padding(bottom = 12.dp), title.isNotBlank()) {
                        isAskingWhy = true
                    }
                }
            else
                WritingPage(
                    "Ask for something",
                    whyItHelps,
                    reason,
                    { reason = it },
                    leave,
                    back = { isAskingWhy = false },
                ) {
                    val label =
                        when {
                            isSending -> "Asking"
                            reason.isBlank() -> "Ask without a reason"
                            else -> "Ask for it"
                        }
                    Main(label, Modifier.padding(bottom = 12.dp), !isSending, { send() })
                }
        }
    }
}

/** Something like it that was asked for before, so the same thing isn't asked twice. */
@Composable
private fun AlreadyAsked(title: String) {
    val floor = LocalPit.current.floor
    val earlier = floor.communityNeeds.findRequestLike(title) ?: return
    Tap(
        { floor.open(FloorPage.Request(earlier.id)) },
        Modifier.fillMaxWidth().padding(bottom = 12.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Label("Already asked for. Is this it?", 15)
            Typed(earlier.title, 20, weight = Bold, lines = 2)
        }
    }
}

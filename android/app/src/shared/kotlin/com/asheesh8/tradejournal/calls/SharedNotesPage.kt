package com.asheesh8.tradejournal.calls

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.calls.CallService
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.floor.Asked
import com.asheesh8.tradejournal.floor.Floor
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.FloorTray
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.LocalLeave
import com.asheesh8.tradejournal.floor.Opened
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import kotlin.math.floor

/** What a group wants to keep: levels, plans, who said what. Everyone in it can change it. */
@Composable
fun SharedNotesPage(chat: String) {
    val pit = LocalPit.current
    val leave = LocalLeave.current
    val service = pit.calls?.service ?: return
    val page = remember(chat) { SharedNotesDraft(chat, service) }
    var isLeaving by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(page) { page.load() }
    val goBack = { if (page.hasChanged) isLeaving = true else leave() }
    LocalPlatform.current.Back(page.hasChanged) { isLeaving = !isLeaving }
    Opened(
        {
            BackBar(pit.floor.name(FloorPage.Chat(chat)), goBack)
            Heading("Notes we share")
        },
        {
            FloorTray(tabs = false) {
                if (isLeaving)
                    Asked(
                        "Leave without saving?",
                        null,
                        "Leave",
                        { isLeaving = false },
                        action = leave,
                    )
                else SaveForEveryone(page)
            }
        },
    ) {
        Column(Modifier.fillMaxSize()) {
            Hair()
            val hint = if (page.isLoaded) "Levels, plans, who said what." else ""
            PageToWriteOn(
                "Notes we share",
                hint,
                page.text,
                Modifier.weight(1f),
                enabled = page.isLoaded,
            ) {
                page.write(it)
            }
        }
    }
}

@Composable
private fun SaveForEveryone(page: SharedNotesDraft) {
    val pit = LocalPit.current
    val focus = LocalFocusManager.current
    Label(
        page.news ?: "Everyone in the group can read and change this.",
        15,
        Modifier.padding(bottom = 12.dp),
    )
    val label = if (page.isSaving) "Saving" else "Save it for everyone"
    Button(label, enabled = page.hasChanged && !page.isSaving) {
        focus.clearFocus()
        pit.work { page.save() }
    }
    Gap(10)
}

/** The notes as they are being written here, and how they were when they last came from the server. */
private class SharedNotesDraft(private val chat: String, private val service: CallService) {
    private var saved by mutableStateOf<String?>(null)
    var text by mutableStateOf("")
        private set

    /** How the last loading or saving went. */
    var news by mutableStateOf<String?>(null)
        private set

    var isSaving by mutableStateOf(false)
        private set

    val isLoaded
        get() = saved != null

    val hasChanged
        get() = isLoaded && text != saved

    fun write(new: String) {
        text = new.take(LONGEST)
    }

    suspend fun load() {
        try {
            val found = service.loadSharedNotes(chat)
            saved = found
            text = found
        } catch (failure: Server.Failure) {
            news = Floor.words(failure)
        }
    }

    suspend fun save() {
        val old = saved ?: return
        val new = text
        isSaving = true
        try {
            val theirs = service.saveSharedNotes(new, old, chat)
            if (theirs == null) {
                saved = new
                news = "Saved."
            } else keepBoth(theirs, new)
        } catch (failure: Server.Failure) {
            news = Floor.words(failure)
        } finally {
            isSaving = false
        }
    }

    private fun keepBoth(theirs: String, mine: String) {
        saved = theirs
        text = "$theirs\n\n$mine"
        news =
            "Someone else saved while I was writing. Theirs is first, mine is under it. " +
                "Save again when it’s right."
    }

    private companion object {
        const val LONGEST = 5000
    }
}

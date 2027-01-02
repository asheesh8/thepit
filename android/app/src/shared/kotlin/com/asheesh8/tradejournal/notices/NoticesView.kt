package com.asheesh8.tradejournal.notices

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.notices.Notice
import com.asheesh8.tradejournal.data.notices.NoticeLine
import com.asheesh8.tradejournal.data.notices.groupIntoLines
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Photo
import com.asheesh8.tradejournal.floor.Pulled
import com.asheesh8.tradejournal.floor.onTheFloor
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Picture
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.newsMark
import com.asheesh8.tradejournal.shared.stacked
import java.time.Instant
import kotlin.math.floor
import kotlinx.coroutines.CancellationException

/** Opens Notices from the top of a tab. A small red square says that something is new. */
@Composable
fun NoticesBell() {
    val pit = LocalPit.current
    if (pit.floor.me == null) return
    val hasNew = pit.floor.notices.hasNew
    val says = if (hasNew) "Notices, something new" else "Notices"
    Tap({ pit.open(Page.Notices) }, says = says, align = Alignment.Center) {
        Box(Modifier.newsMark(hasNew, LocalSurface.current.mark)) { Picture(Symbol.Bell) }
    }
}

/** What others did about me, all in one place, so that it never has to interrupt. */
@Composable
fun NoticesView() {
    val pit = LocalPit.current
    val book = pit.floor.notices
    var hasFailed by remember { mutableStateOf(false) }
    // Where "new" began when the page opened, so that nothing moves while it is read.
    val newSince = remember { book.seenUntil }
    suspend fun load() {
        hasFailed = false
        try {
            pit.floor.me?.let { book.load(it.id) }
            book.markSeen()
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: Exception) {
            hasFailed = book.notices == null
        }
    }
    LaunchedEffect(Unit) { load() }
    val top: @Composable () -> Unit = {
        Column {
            Behind(
                end = {
                    if (!stacked) Small("What can interrupt me") { pit.open(Page.Interruptions) }
                }
            )
            Heading("Notices")
        }
    }
    Screen(top) {
        Pulled({ load() }) {
            Ground {
                if (hasFailed) NothingCame { pit.work { load() } } else NoticeLists(book, newSince)
                // Large words don't fit beside the way back.
                if (stacked)
                    Block {
                        Detail("What can interrupt me", first = true) {
                            pit.open(Page.Interruptions)
                        }
                    }
            }
        }
    }
}

@Composable
private fun NothingCame(tryAgain: () -> Unit) {
    Quiet("I couldn’t get the notices. Is there a connection?")
    Block { Detail("Try again", first = true, open = tryAgain) }
}

@Composable
private fun ColumnScope.NoticeLists(book: NoticeBook, newSince: Instant) {
    val notices = book.notices
    when {
        notices == null -> Quiet("Looking for what’s new.")
        notices.isEmpty() -> Quiet("When someone follows me or writes on my trades, it waits here.")
        else -> {
            val new = book.findNew(newSince)
            NoticeList("New", new)
            NoticeList("Earlier", notices - new.toSet())
        }
    }
}

@Composable
private fun NoticeList(title: String, notices: List<Notice>) {
    if (notices.isEmpty()) return
    Group(title)
    Block {
        notices.groupIntoLines().forEachIndexed { i, line ->
            if (i > 0) Hair()
            OpeningRow(line)
        }
    }
}

/** A notice that opens what it is about. Following is about nothing but the person. */
@Composable
private fun OpeningRow(line: NoticeLine) {
    val pit = LocalPit.current
    val subject = line.notice.subject
    if (subject == null) NoticeRow(line, Modifier.semantics(mergeDescendants = true) {})
    else
        Tap({ pit.openOnFloor(subject) }, Modifier.fillMaxWidth(), says = spokenLine(line)) {
            NoticeRow(line)
        }
}

@Composable
private fun spokenLine(line: NoticeLine) =
    listOfNotNull("${line.notice.name} ${line.deed}", line.notice.words, onTheFloor(line.notice.at)).joinToString(", ")

private fun Pit.openOnFloor(subject: FloorItem.Ref) {
    show(Tab.Floor)
    floor.open(FloorPage.Item(subject))
}

@Composable
private fun NoticeRow(line: NoticeLine, modifier: Modifier = Modifier) {
    val notice = line.notice
    val soft = LocalSurface.current.soft
    Row(modifier.fillMaxWidth().padding(14.dp), Arrangement.spacedBy(12.dp)) {
        Photo(notice.name, notice.photo, 40.dp)
        Column(Modifier.weight(1f)) {
            Words(listOf(mine(notice.name), app(line.deed)), 18)
            val words = notice.words
            if (!words.isNullOrEmpty()) Ink(soft) { Label(words, 16, lines = 2) }
        }
        Ink(soft) { Short(onTheFloor(notice.at), 14, Modifier.padding(top = 3.dp)) }
    }
}

/** Small gray words between blocks. */
@Composable
fun Quiet(words: String) = Ink(LocalSurface.current.soft) { Label(words, 16, Modifier.padding(horizontal = 14.dp)) }

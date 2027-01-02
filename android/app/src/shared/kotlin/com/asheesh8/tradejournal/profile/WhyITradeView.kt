package com.asheesh8.tradejournal.profile

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.floor.Trouble
import com.asheesh8.tradejournal.floor.tryQuietly
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Question
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Scrolling
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.WritingPage
import com.asheesh8.tradejournal.shared.stacked

/** The website has no limit, so a why from there can be longer. */
private const val LONGEST_WHY = 120

private val whyITrade =
    Question(
        "I do this",
        "to buy a house",
        LONGEST_WHY,
        "I’ll see it each morning, just before I sign.",
    )

/** Why they do this, in their own words. It stays on the phone until they put it on their page. */
@Composable
fun WhyITradeView() {
    val pit = LocalPit.current
    val why = pit.store.why
    var isWriting by rememberSaveable { mutableStateOf(false) }
    val page = rememberMyWhyPage()
    LaunchedEffect(page) { page.load() }
    Box(Modifier.fillMaxSize()) {
        if (why != null && !isWriting) ReadWhy(why, page) { isWriting = true }
        else WriteWhy(page) { if (pit.store.why == null) pit.back() else isWriting = false }
        // The Floor says what went wrong on its own pages. This page is outside it.
        Trouble()
    }
}

@Composable
private fun ReadWhy(why: String, page: MyWhyPage, change: () -> Unit) {
    val top: @Composable () -> Unit = {
        Column {
            Behind()
            Heading("Why I trade")
        }
    }
    Screen(top, { WhyButtons(why, page, change) }) {
        Scrolling {
            Words(listOf(app("I do this"), mine(why.ended)), if (why.length > 60) 34 else 40)
            val whoSeesIt = if (page.isShown) "It’s on my page too." else "Nobody else sees it."
            Words(listOf(app("I see it each morning, just before I sign."), app(whoSeesIt)), 19)
        }
    }
}

@Composable
private fun WhyButtons(why: String, page: MyWhyPage, change: () -> Unit) {
    val changeIt: @Composable (Modifier) -> Unit = { Button("Change it", it, onClick = change) }
    val showIt: @Composable (Modifier) -> Unit = { modifier ->
        val label = if (page.isShown) "Take it off my page" else "Show it on my page"
        Button(label, modifier, outlined = true, enabled = !page.isSending) {
            page.show(if (page.isShown) "" else why)
        }
    }
    Column(Modifier.padding(bottom = 10.dp), Arrangement.spacedBy(10.dp)) {
        when {
            !page.exists -> changeIt(Modifier)
            stacked -> {
                changeIt(Modifier)
                showIt(Modifier)
            }
            else -> Beside(changeIt, showIt)
        }
    }
}

@Composable
private fun WriteWhy(page: MyWhyPage, done: () -> Unit) {
    val pit = LocalPit.current
    val before = pit.store.why
    var text by rememberSaveable { mutableStateOf(before.orEmpty()) }
    fun keep(why: String?) {
        pit.store.why = why
        // The one on my page is the same one, so it changes too.
        if (page.isShown) page.show(why.orEmpty())
        done()
    }
    WritingPage("Why I trade", whyITrade, text, { text = it }, cancel = done) {
        Row(
            Modifier.padding(bottom = 12.dp),
            Arrangement.spacedBy(20.dp),
            Alignment.CenterVertically,
        ) {
            if (before != null) Plain("Delete it") { keep(null) }
            Main("Keep it", enabled = text.isNotBlank() && !page.isSending) { keep(text.trim()) }
        }
    }
}

/** The why on my own page on the Floor, where others read it. Without a sign-in there is no such page. */
private class MyWhyPage(private val pit: Pit) {
    private val floor = pit.floor
    private val me
        get() = floor.me?.id?.takeIf { floor.service?.isOpen == true }

    private val shown
        get() = me?.let(floor.profileDetails::details)?.why.orEmpty()

    val exists
        get() = me != null

    val isShown
        get() = shown.isNotEmpty()

    var isSending by mutableStateOf(false)
        private set

    suspend fun load() {
        if (floor.service?.isOpen == true && floor.me == null) floor.enter()
        val me = me ?: return
        tryQuietly { floor.profileDetails.load(me) }
        // One that was written on the website comes along.
        if (pit.store.why == null && isShown) pit.store.why = shown
    }

    /** An empty one takes it off. */
    fun show(why: String) {
        val me = me ?: return
        if (isSending) return
        isSending = true
        pit.work {
            floor.attempt { floor.profileDetails.showWhy(why, me) }
            isSending = false
        }
    }
}

@Composable
private fun rememberMyWhyPage(): MyWhyPage {
    val pit = LocalPit.current
    return remember(pit) { MyWhyPage(pit) }
}

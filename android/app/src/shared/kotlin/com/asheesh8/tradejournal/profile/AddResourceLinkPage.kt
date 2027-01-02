package com.asheesh8.tradejournal.profile

import androidx.compose.foundation.layout.Box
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
import com.asheesh8.tradejournal.data.floor.LinkCategory
import com.asheesh8.tradejournal.data.floor.ResourceLink
import com.asheesh8.tradejournal.data.floor.readSiteName
import com.asheesh8.tradejournal.data.floor.readWebAddress
import com.asheesh8.tradejournal.floor.LocalLeave
import com.asheesh8.tradejournal.floor.settles
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Question
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.WritingPage

private enum class LinkStep {
    Address,
    Title,
    Category,
}

private val whereItIs = Question("It’s at", "youtube.com/…", ResourceLink.LONGEST_ADDRESS, isAddress = true)
private val whatItIsCalled = Question("It’s called", "the mentorship", ResourceLink.LONGEST_TITLE)

private const val NAME = "What shaped me"

/** Adding something that shaped them: where it is, what it is called, and what kind it is. */
@Composable
fun AddResourceLinkPage() {
    val leave = LocalLeave.current
    var step by rememberSaveable { mutableStateOf(LinkStep.Address) }
    var address by rememberSaveable { mutableStateOf("") }
    var title by rememberSaveable { mutableStateOf("") }
    Box(Modifier.settles(0.dp)) {
        key(step) {
            when (step) {
                LinkStep.Address ->
                    WritingPage(NAME, whereItIs, address, { address = it }, leave) {
                        NextButton(readWebAddress(address) != null) { step = LinkStep.Title }
                    }
                LinkStep.Title ->
                    WritingPage(
                        NAME,
                        whatItIsCalled,
                        title,
                        { title = it },
                        leave,
                        back = { step = LinkStep.Address },
                    ) {
                        NextButton(title.isNotBlank()) { step = LinkStep.Category }
                    }
                LinkStep.Category -> ChooseCategory(title.trim(), address) { step = LinkStep.Title }
            }
        }
    }
}

@Composable
private fun NextButton(enabled: Boolean, next: () -> Unit) =
    Main("Next", Modifier.padding(bottom = 12.dp), enabled, next)

@Composable
private fun ChooseCategory(title: String, address: String, back: () -> Unit) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var isSending by remember { mutableStateOf(false) }
    fun add(category: LinkCategory) {
        val me = floor.me?.id ?: return
        val url = readWebAddress(address) ?: return
        if (isSending) return
        isSending = true
        pit.work {
            if (floor.attempt { floor.profileDetails.addLink(title, url, category, me) }) leave()
            isSending = false
        }
    }
    val sentence = listOf(mine(title), app("on ${readSiteName(address)} is"), blank)
    Asking(NAME, sentence, 44, leave, back) {
        Tray {
            for (category in LinkCategory.entries) Answer(category.answer, 34, 56) { add(category) }
        }
    }
}

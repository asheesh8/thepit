package com.asheesh8.tradejournal.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.ProfileDetails
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.floor.ResourceLink
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.FloorTop
import com.asheesh8.tradejournal.floor.FloorTray
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Opened
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.floor.settles
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Ends
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.blockEdge
import com.asheesh8.tradejournal.shared.page

/** Why somebody trades, and the videos, books and pages that shaped how. My own why has a page to itself. */
@Composable
fun ResourceLinksPage(person: String, name: String) {
    val floor = LocalPit.current.floor
    val isMine = person == floor.me?.id
    val details = floor.profileDetails.details(person)
    val links = details?.links.orEmpty()
    val isInFront = floor.top == FloorPage.ResourceLinks(person, name)
    LaunchedEffect(isInFront) { if (isInFront) floor.attempt { floor.profileDetails.load(person) } }
    val look = LocalLook.current
    Opened(
        { FloorTop() },
        { FloorTray { if (isMine) Go("Add something") { floor.open(FloorPage.AddResourceLink) } } },
    ) {
        // The gray behind the links goes on to the bottom of the page, however few there are.
        Column(
            Modifier.fillMaxSize()
                .settles()
                .background(if (links.isEmpty()) look.paper else look.ground)
                .verticalScroll(rememberScrollState())
        ) {
            Box(Modifier.fillMaxWidth().background(look.paper).page(20.dp).padding(vertical = 20.dp)) {
                Words(if (isMine) myHeadline(details) else headlineFor(name, details), 40)
            }
            if (links.isNotEmpty()) LinkList(links, isMine, person, name)
        }
    }
}

/** Nothing until they have arrived, so the page never says "nothing" and then changes its mind. */
private fun myHeadline(details: ProfileDetails?): List<Phrase> =
    when (details?.links?.isEmpty()) {
        null -> emptyList()
        true -> listOf(app("What shaped how I trade?"), mine("A video, a book, a teacher."))
        false -> listOf(app("This shaped"), mine("how I trade."))
    }

private fun headlineFor(name: String, details: ProfileDetails?): List<Phrase> =
    when {
        details == null -> emptyList()
        // In their own voice, because what they wrote can say "my".
        details.why.isNotEmpty() -> listOf(mine("$name:"), app("I do this"), mine(details.why.ended))
        details.links.isEmpty() -> listOf(mine(name), app("hasn’t listed anything yet."))
        else -> listOf(app("This shaped how"), mine(name), app("trades."))
    }

@Composable
private fun LinkList(links: List<ResourceLink>, isMine: Boolean, person: String, name: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    Hair()
    Column(
        Modifier.padding(horizontal = blockEdge, vertical = 12.dp),
        Arrangement.spacedBy(12.dp),
    ) {
        for (link in links) {
            if (isMine)
                LinkBlock(link, "Take it off") {
                    pit.work { floor.attempt { floor.profileDetails.removeLink(link.id, person) } }
                }
            else
                LinkBlock(link, "Report") {
                    floor.open(FloorPage.Report(Reported("resource", link.id, person, name)))
                }
        }
        Ink(LocalSurface.current.soft) {
            Label("These open outside the app.", 15, Modifier.padding(horizontal = 2.dp))
        }
    }
}

/** One link: what kind it is, what it is called, and the site it goes to. */
@Composable
private fun LinkBlock(link: ResourceLink, actionName: String, action: () -> Unit) {
    val platform = LocalPlatform.current
    val says = "${link.title}. ${link.category.label} on ${link.siteName}. Opens outside the app."
    Block {
        Ink(LocalSurface.current.soft) {
            Ends(Modifier.padding(horizontal = 14.dp)) {
                Label(link.category.label, 14)
                Tap(action, says = "$actionName: ${link.title}") { Label(actionName, 14) }
            }
        }
        Tap({ link.webAddress?.let(platform::open) }, Modifier.fillMaxWidth(), says = says) {
            Column(
                Modifier.padding(start = 14.dp, end = 14.dp, bottom = 14.dp),
                Arrangement.spacedBy(4.dp),
            ) {
                Typed(link.title, 21, weight = Bold)
                Ink(LocalSurface.current.soft) { Label(link.siteName, 15, lines = 1) }
            }
        }
    }
}

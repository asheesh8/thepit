package com.asheesh8.tradejournal.profile

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.countBadges
import com.asheesh8.tradejournal.rules.highestEarned
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.blockEdge

/** One row on somebody's page that opens why they trade and what shaped them. Not there when they wrote neither. */
@Composable
fun PersonDetailsBlock(person: FloorPerson) {
    val floor = LocalPit.current.floor
    val details = floor.profileDetails.details(person.id) ?: return
    val name =
        when {
            details.why.isNotEmpty() -> "Why ${person.name} trades"
            details.links.isNotEmpty() -> "What shaped ${person.name}"
            else -> return
        }
    Block(Modifier.padding(horizontal = blockEdge)) {
        Detail(name, first = true) { floor.open(FloorPage.ResourceLinks(person.id, person.name)) }
    }
}

/** Two rows for a block on my page: why I trade, and my badges. */
@Composable
fun WhyAndBadgesRows(first: Boolean) {
    val pit = LocalPit.current
    val earned = countBadges(pit.ledger.book).highestEarned.size
    Detail("Why I trade", first = first) { pit.open(Page.WhyITrade) }
    Detail("Badges", if (earned == 0) "" else "$earned earned") { pit.open(Page.Badges) }
}

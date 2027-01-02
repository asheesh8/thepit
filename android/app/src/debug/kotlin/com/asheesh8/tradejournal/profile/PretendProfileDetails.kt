package com.asheesh8.tradejournal.profile

import com.asheesh8.tradejournal.data.floor.LinkCategory
import com.asheesh8.tradejournal.data.floor.ProfileDetails
import com.asheesh8.tradejournal.data.floor.ProfileDetailsService
import com.asheesh8.tradejournal.data.floor.ResourceLink
import com.asheesh8.tradejournal.data.sync.Server
import java.util.UUID

/** Made-up whys and links, for trying the app out and for tests. Nothing leaves the phone. */
class PretendProfileDetails(private val me: String) : ProfileDetailsService {
    private var mine = ProfileDetails()
    private val reported = mutableSetOf<String>()

    /** Everyone but the trader has the same page. */
    private val everyoneElse =
        ProfileDetails(
            why = "to be home when my daughter gets out of school",
            links =
                listOf(
                    link(
                        "The 2022 mentorship, all of it, twice",
                        "https://www.youtube.com/",
                        LinkCategory.Mentorship,
                    ),
                    link(
                        "Trading in the Zone",
                        "https://www.goodreads.com/",
                        LinkCategory.Psychology,
                    ),
                    link(
                        "The calendar I check first",
                        "https://www.bls.gov/schedule/",
                        LinkCategory.Tools,
                    ),
                ),
        )

    override suspend fun loadDetails(person: String): ProfileDetails {
        if (person == me) return mine
        return everyoneElse.copy(links = everyoneElse.links.filter { it.id !in reported })
    }

    override suspend fun showWhy(why: String) {
        refuseRudeWords(why)
        mine = mine.copy(why = why)
    }

    override suspend fun addLink(
        title: String,
        address: String,
        category: LinkCategory,
        position: Int,
    ) {
        refuseRudeWords(title)
        mine = mine.copy(links = mine.links + link(title, address, category))
    }

    override suspend fun removeLink(id: String) {
        mine = mine.copy(links = mine.links.filter { it.id != id })
    }

    /** It is gone for whoever reported it. */
    fun hide(link: String) {
        reported += link
    }

    private fun link(title: String, address: String, category: LinkCategory) =
        ResourceLink(UUID.randomUUID().toString(), title, address, category)
}

/** Stands in for the server's word filter, with one word that is on its list. */
fun refuseRudeWords(vararg texts: String) {
    if (texts.any { "kys" in it.lowercase() }) throw Server.Failure.TurnedDown(422)
}

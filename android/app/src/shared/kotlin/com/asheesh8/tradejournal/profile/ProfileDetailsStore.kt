package com.asheesh8.tradejournal.profile

import androidx.compose.runtime.mutableStateMapOf
import com.asheesh8.tradejournal.data.floor.LinkCategory
import com.asheesh8.tradejournal.data.floor.ProfileDetails
import com.asheesh8.tradejournal.data.floor.ProfileDetailsService

/**
 * The whys and links of everyone whose page was opened, and the trader's own. Everything that talks to the server can
 * throw.
 */
class ProfileDetailsStore(
    /** Null when the app has no server. */
    private val service: ProfileDetailsService?
) {
    private val detailsByPerson = mutableStateMapOf<String, ProfileDetails>()

    /** Null until they arrive. */
    fun details(person: String): ProfileDetails? = detailsByPerson[person]

    suspend fun load(person: String) {
        val service = service ?: return
        detailsByPerson[person] = service.loadDetails(person) ?: ProfileDetails()
    }

    /** Puts the why on [me]'s page, where others can read it. An empty one takes it off. */
    suspend fun showWhy(why: String, me: String) {
        service?.showWhy(why)
        change(me) { it.copy(why = why) }
    }

    /** A new link goes last. */
    suspend fun addLink(title: String, address: String, category: LinkCategory, me: String) {
        val position = details(me)?.links?.size ?: 0
        service?.addLink(title, address, category, position)
        load(me)
    }

    suspend fun removeLink(id: String, me: String) {
        service?.removeLink(id)
        change(me) { details -> details.copy(links = details.links.filter { it.id != id }) }
    }

    /** For when somebody else signs in. */
    fun forget() = detailsByPerson.clear()

    private fun change(person: String, edit: (ProfileDetails) -> ProfileDetails) {
        detailsByPerson[person] = edit(details(person) ?: ProfileDetails())
    }
}

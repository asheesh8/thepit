package com.asheesh8.tradejournal.communityneeds

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.floor.CommunityNeedsService
import com.asheesh8.tradejournal.data.floor.FeatureRequest
import com.asheesh8.tradejournal.data.floor.RequestStatus
import com.asheesh8.tradejournal.data.floor.findMostLike

/** The three lists of Community Needs, in order. */
enum class NeedsSection(val title: String) {
    Wanted("Wanted"),
    Built("Built"),
    NotNow("Not now");

    companion object {
        fun of(status: RequestStatus) =
            when (status) {
                RequestStatus.Built -> Built
                RequestStatus.NotNow -> NotNow
                else -> Wanted
            }
    }
}

/**
 * What traders asked the app to do, as far as this phone knows. Its pages read from here and change it from here.
 * Everything that talks to the server can throw.
 */
class CommunityNeeds(
    /** Null when the app has no server. */
    private val service: CommunityNeedsService?
) {
    var section by mutableStateOf(NeedsSection.Wanted)
        private set

    /** Null until the first time they arrive. */
    var requests by mutableStateOf<List<FeatureRequest>?>(null)
        private set

    /** This trader runs the app, so they can change where a request stands. */
    var isOwner by mutableStateOf(false)
        private set

    val requestsInSection
        get() = requests?.filter { NeedsSection.of(it.status) == section }

    fun findRequest(id: String) = requests?.firstOrNull { it.id == id }

    /** Something like this that was asked for before. */
    fun findRequestLike(typed: String) = requests?.findMostLike(typed)

    fun openSection(section: NeedsSection) {
        this.section = section
    }

    suspend fun load() {
        val list = service?.loadRequests() ?: return
        isOwner = list.isOwner
        requests = keepPlaces(list.requests)
    }

    suspend fun ask(title: String, reason: String) {
        service?.ask(title.replaceFirstChar(Char::uppercase), reason)
        load()
        section = NeedsSection.Wanted
    }

    /** Shows at once, and goes back if the server says no. */
    suspend fun toggleVote(request: FeatureRequest) {
        val wantsIt = !request.hasMyVote
        showVote(wantsIt, request.id)
        var isSent = false
        try {
            service?.setVote(wantsIt, request.id)
            isSent = true
        } finally {
            if (!isSent) showVote(!wantsIt, request.id)
        }
    }

    suspend fun setStatus(status: RequestStatus, id: String) {
        service?.setStatus(status, id)
        change(id) { it.copy(status = status) }
    }

    suspend fun takeDown(id: String) {
        service?.takeDown(id)
        requests = requests?.filter { it.id != id }
    }

    /** For when somebody else signs in. */
    fun forget() {
        requests = null
        isOwner = false
        section = NeedsSection.Wanted
    }

    /**
     * A vote can change the server's order. Requests already on the screen keep their places, so that nothing moves
     * under a finger, and new ones go on top.
     */
    private fun keepPlaces(new: List<FeatureRequest>): List<FeatureRequest> {
        val shownIds = requests?.map { it.id } ?: return new
        val newById = new.associateBy { it.id }
        return new.filter { it.id !in shownIds } + shownIds.mapNotNull(newById::get)
    }

    private fun showVote(wantsIt: Boolean, id: String) =
        change(id) { request ->
            // The list may have been loaded again since the tap, with the vote already in it.
            if (request.hasMyVote == wantsIt) return@change request
            val votes = request.voteCount + if (wantsIt) 1 else -1
            request.copy(hasMyVote = wantsIt, voteCount = votes)
        }

    private fun change(id: String, edit: (FeatureRequest) -> FeatureRequest) {
        requests = requests?.map { if (it.id == id) edit(it) else it }
    }
}

/** From the list or from a request's own page. Says what went wrong if it doesn't work. */
fun Pit.toggleVote(request: FeatureRequest) = work {
    floor.attempt { floor.communityNeeds.toggleVote(request) }
}

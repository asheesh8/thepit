package com.asheesh8.tradejournal.communityneeds

import com.asheesh8.tradejournal.data.floor.CommunityNeedsService
import com.asheesh8.tradejournal.data.floor.FeatureRequest
import com.asheesh8.tradejournal.data.floor.FeatureRequestList
import com.asheesh8.tradejournal.data.floor.RequestStatus
import com.asheesh8.tradejournal.profile.refuseRudeWords
import com.asheesh8.tradejournal.rules.Clock
import java.time.Duration
import java.util.UUID

/** Made-up requests, for trying the app out and for tests. Nothing leaves the phone. */
class PretendCommunityNeeds(private val me: String, private val isOwner: Boolean) : CommunityNeedsService {
    private var requests = examples()

    override suspend fun loadRequests() = FeatureRequestList(isOwner, requests)

    override suspend fun ask(title: String, reason: String) {
        refuseRudeWords(title, reason)
        requests = requests + request("me_trading", title, reason, votes = 1, by = me, hasMyVote = true)
    }

    override suspend fun setVote(wantsIt: Boolean, request: String) =
        change(request) {
            val votes = it.voteCount + if (wantsIt) 1 else -1
            if (it.hasMyVote == wantsIt) it else it.copy(hasMyVote = wantsIt, voteCount = votes)
        }

    override suspend fun setStatus(status: RequestStatus, request: String) =
        change(request) { it.copy(status = status) }

    override suspend fun takeDown(request: String) {
        requests = requests.filter { it.id != request }
    }

    /** It is gone for whoever reported it. */
    fun hide(request: String) {
        requests = requests.filter { it.id != request }
    }

    private fun change(id: String, edit: (FeatureRequest) -> FeatureRequest) {
        requests = requests.map { if (it.id == id) edit(it) else it }
    }

    private fun request(
        author: String,
        title: String,
        reason: String = "",
        status: RequestStatus = RequestStatus.Waiting,
        votes: Int,
        daysAgo: Long = 0,
        by: String = UUID.randomUUID().toString(),
        hasMyVote: Boolean = false,
    ) =
        FeatureRequest(
            id = UUID.randomUUID().toString(),
            authorId = by,
            authorName = author,
            title = title,
            reason = reason,
            status = status,
            askedAt = Clock.now.minus(Duration.ofDays(daysAgo)),
            voteCount = votes,
            hasMyVote = hasMyVote,
        )

    private fun examples(): List<FeatureRequest> {
        val sessions = "I think my New York trades are worse than London, but I can’t check it."
        val typing = "Typing twelve trades after a red day is the last thing I want to do."
        val building = RequestStatus.Building
        return listOf(
            request(
                "dee_trades",
                "See my trades by session",
                sessions,
                building,
                14,
                9,
                hasMyVote = true,
            ),
            request("marcus", "Bring trades in from Topstep", typing, RequestStatus.Planned, 11, 6),
            request("lena_es", "A widget with what’s left today", votes = 6, daysAgo = 3),
            request(
                "kofi",
                "Remind me to close the day",
                "I forget on the green days.",
                votes = 4,
                daysAgo = 1,
            ),
            request(
                "marcus",
                "Chart pictures on a trade",
                status = RequestStatus.Built,
                votes = 9,
                daysAgo = 30,
            ),
            request(
                "tobias",
                "Copy trades from someone else",
                status = RequestStatus.NotNow,
                votes = 2,
                daysAgo = 20,
            ),
        )
    }
}

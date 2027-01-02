package com.asheesh8.tradejournal.data.floor

/** Where requests come from: ThePit's server, or made-up ones for trying the app out. */
interface CommunityNeedsService {
    suspend fun loadRequests(): FeatureRequestList

    suspend fun ask(title: String, reason: String)

    suspend fun setVote(wantsIt: Boolean, request: String)

    /** Only for whoever runs the app. The database checks. */
    suspend fun setStatus(status: RequestStatus, request: String)

    suspend fun takeDown(request: String)
}

class LiveCommunityNeeds(private val floor: LiveFloorService) : CommunityNeedsService {
    override suspend fun loadRequests() =
        floor.one("needs_list", FeatureRequestList.serializer()) ?: FeatureRequestList()

    override suspend fun ask(title: String, reason: String) {
        floor.call("ask_need", "title" to title, "details" to reason)
    }

    override suspend fun setVote(wantsIt: Boolean, request: String) {
        val id = floor.key(request)
        if (!wantsIt) {
            floor.write(
                "feature_request_votes?request_id=eq.$id&user_id=eq.${floor.mine}",
                method = "DELETE",
            )
            return
        }
        floor.write(
            "feature_request_votes?on_conflict=request_id,user_id",
            floor.row("request_id" to id, "user_id" to floor.mine),
            // A vote that is sent twice still counts once.
            prefer = "resolution=ignore-duplicates",
        )
    }

    override suspend fun setStatus(status: RequestStatus, request: String) {
        val name = RequestStatus.serializer().descriptor.getElementName(status.ordinal)
        floor.write(
            "feature_requests?id=eq.${floor.key(request)}",
            floor.row("status" to name),
            "PATCH",
        )
    }

    override suspend fun takeDown(request: String) =
        floor.write("feature_requests?id=eq.${floor.key(request)}", method = "DELETE")
}

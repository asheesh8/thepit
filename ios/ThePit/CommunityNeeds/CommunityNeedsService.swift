import Foundation

/// Where requests come from: ThePit's server, or made-up ones for trying the app out.
@MainActor protocol CommunityNeedsService: AnyObject {
    func loadRequests() async throws -> FeatureRequestList
    func ask(for title: String, because reason: String) async throws
    func setVote(_ wantsIt: Bool, for request: UUID) async throws
    /// Only for whoever runs the app. The database checks.
    func setStatus(_ status: FeatureRequest.Status, of request: UUID) async throws
    func takeDown(request: UUID) async throws
}

extension LiveFloorService: CommunityNeedsService {
    var communityNeeds: CommunityNeedsService { self }

    func loadRequests() async throws -> FeatureRequestList {
        try await call("needs_list") ?? FeatureRequestList()
    }

    func ask(for title: String, because reason: String) async throws {
        let _: UUID? = try await call("ask_need", ["title": title, "details": reason])
    }

    func setVote(_ wantsIt: Bool, for request: UUID) async throws {
        let me = try mine()
        if wantsIt {
            try await write(
                "feature_request_votes?on_conflict=request_id,user_id",
                ["request_id": request.key, "user_id": me],
                // A vote that is sent twice still counts once.
                prefer: "resolution=ignore-duplicates"
            )
        } else {
            try await write("feature_request_votes?request_id=eq.\(request.key)&user_id=eq.\(me)", method: "DELETE")
        }
    }

    func setStatus(_ status: FeatureRequest.Status, of request: UUID) async throws {
        try await write("feature_requests?id=eq.\(request.key)", ["status": status.rawValue], method: "PATCH")
    }

    func takeDown(request: UUID) async throws {
        try await write("feature_requests?id=eq.\(request.key)", method: "DELETE")
    }
}

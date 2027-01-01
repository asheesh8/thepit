import Foundation

/// Something a trader asked the app to do.
struct FeatureRequest: Codable, Identifiable, Equatable {
    /// The server's limit too.
    static let longestTitle = 100
    /// Shorter than the server's 1,000, so that a request stays quick to read.
    static let longestReason = 300

    var id: UUID
    var authorID: UUID
    var authorName: String
    var title: String
    /// Why it would help. Empty when they gave no reason.
    var reason = ""
    var status = Status.open
    var askedAt: Date
    var voteCount = 0
    var hasMyVote = false

    /// The server's names.
    private enum CodingKeys: String, CodingKey {
        case id
        case authorID = "by"
        case authorName = "name"
        case title
        case reason = "details"
        case status
        case askedAt = "at"
        case voteCount = "votes"
        case hasMyVote = "mine"
    }

    /// Where a request stands. The names are the database's.
    enum Status: String, Codable, CaseIterable {
        case open, planned, building, shipped, declined

        var label: String {
            switch self {
            case .open: "Waiting"
            case .planned: "Planned"
            case .building: "Being built"
            case .shipped: "Built"
            case .declined: "Not now"
            }
        }

        /// Once something is built or turned down, there is nothing left to vote for.
        var acceptsVotes: Bool {
            switch self {
            case .open, .planned, .building: true
            case .shipped, .declined: false
            }
        }
    }
}

/// Everything asked for, as the server sends it.
struct FeatureRequestList: Codable, Equatable {
    /// This trader runs the app, so they can change where a request stands.
    var isOwner = false
    var requests: [FeatureRequest] = []

    /// The server's names.
    private enum CodingKeys: String, CodingKey {
        case isOwner = "owner"
        case requests = "needs"
    }
}

// MARK: Already asked for

extension [FeatureRequest] {
    /// The request that shares the most telling words with what is being typed, so the same thing isn't asked twice.
    func mostLike(_ typed: String) -> FeatureRequest? {
        let typedWords = typed.tellingWords
        var best: FeatureRequest?
        var mostShared = 0
        for request in self {
            let shared = request.title.tellingWords.intersection(typedWords).count
            // Only more, not the same, so that an older request wins over a newer copy of it.
            if shared > mostShared {
                best = request
                mostShared = shared
            }
        }
        return best
    }
}

private extension String {
    /// Words that nearly every request has, so they say nothing about whether two are alike.
    static let commonWords: Set<String> = [
        "trade", "trades", "trading", "trader", "traders", "journal",
        "need", "want", "make", "show", "have", "able", "would", "could",
        "that", "this", "them", "they", "your", "with", "when", "from", "into", "more",
    ]

    var tellingWords: Set<String> {
        let words = lowercased().split { !$0.isLetter }.map(String.init)
        return Set(words.filter { $0.count > 3 }).subtracting(Self.commonWords)
    }
}

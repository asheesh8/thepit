import Foundation

/// Only pictures kept on our own server are loaded. An old post can hold a link to anywhere, and loading it would tell
/// that place who is looking.
enum Pictures {
    /// Set once, when the app starts.
    nonisolated(unsafe) static var server: URL?
    static func url(_ address: String?) -> URL? {
        #if DEBUG
        // The made-up people's pictures are on the phone.
        if let address, server == nil, address.hasPrefix(URL.temporaryDirectory.absoluteString) {
            return URL(string: address)
        }
        #endif
        guard let address, let server,
            address.hasPrefix(server.appending(path: "storage/v1/object/public/").absoluteString),
            !address.contains("..")
        else { return nil }
        return URL(string: address)
    }
}

/// What traders put on the Floor: a shared trade, or something they said.
struct FloorItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case trade, post }
    struct Ref: Hashable {
        var kind: Kind
        var id: UUID
    }

    var kind: Kind
    var id: UUID
    var at: Date
    var by: UUID
    var name: String
    var photo: String?
    var symbol: String?
    var side: String?
    /// Whole dollars. Nil when the trader didn't say.
    var result: Int?
    var tags: [String]?
    var body = ""
    /// What they'd do differently, from the website's form.
    var next: String?
    /// A backtest, not real money.
    var practice: Bool?
    var picture: String?
    var shared = true
    var props = 0
    /// This trader gave props.
    var mine = false
    var replies = 0

    var ref: Ref { Ref(kind: kind, id: id) }
    var chart: URL? { Pictures.url(picture) }

    /// How a long post begins, for the feed. Nil when all of it fits there.
    var beginning: String? {
        let lines = body.split(whereSeparator: \.isNewline)
        guard body.count > 320 || lines.count > 8 else { return nil }
        let start = String(lines.prefix(6).joined(separator: "\n").prefix(240))
        return (start.lastIndex(of: " ").map { String(start[..<$0]) } ?? start) + "…"
    }
    /// "Short MNQ".
    var what: String? {
        let words = [side == "flat" ? nil : side?.capitalized, symbol].compactMap { $0 }.filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
    private static let faults = [
        ("chased", "chased it"), ("revenge", "revenge"), ("fomo", "FOMO"), ("boredom", "bored"),
    ]
    /// Why it wasn't in the plan, in a word or two.
    var fault: String? { inPlan == false ? Self.faults.first { tags?.contains($0.0) == true }?.1 : nil }
    /// What else the trader marked on it: "Went too big and moved my stop."
    var more: String? {
        let told = inPlan == false ? Self.faults.first { tags?.contains($0.0) == true }?.0 : nil
        let words = Self.did.filter { tags?.contains($0.0) == true && $0.0 != told }.prefix(2).map(\.1).joined(
            separator: " and "
        )
        return kind == .trade && !words.isEmpty ? words.prefix(1).uppercased() + words.dropFirst() + "." : nil
    }

    private static let off: Set = ["unplanned", "fomo", "revenge", "chased", "boredom"]
    /// Nil when the trader didn't say either way.
    var inPlan: Bool? {
        guard kind == .trade, let tags else { return nil }
        if !Self.off.isDisjoint(with: tags) { return false }
        return tags.contains("planned") || tags.contains("followed_rules") ? true : nil
    }

    private static let did = [
        ("chased", "chased it"), ("revenge", "was getting it back"), ("fomo", "was scared of missing it"),
        ("boredom", "was bored"),
        ("oversized", "went too big"), ("moved_stop", "moved my stop"), ("held_too_long", "held too long"),
        ("cut_early", "took profit early"),
        ("hesitated", "hesitated"), ("clean_entry", "got a clean entry"), ("scaled_well", "scaled well"),
    ]

    /// The trade as its trader would say it, or their own words.
    var sentence: [Phrase] {
        guard kind == .trade else { return body.isEmpty ? [] : [.mine(body)] }
        let what = [side == "flat" ? nil : side, symbol].compactMap { $0 }.filter { !$0.isEmpty }.joined(
            separator: "\u{A0}"
        )
        var words: [Phrase] = practice == true ? [.app("In a backtest,")] : []
        switch result {
        case nil: words += [.app("I traded")]
        case 0?: words += [.app("I"), .mine("broke even")]
        case let result?: words += [.app(result < 0 ? "I lost" : "I made"), .mine(abs(result).dollars)]
        }
        words.append(.mine((what.isEmpty ? "a trade" : what) + "."))
        switch inPlan {
        case true?: words += [.app("It was"), .mine("in my plan.")]
        case false?: words += [.app("It was"), .mine("not in my plan.")]
        case nil: break
        }
        // Two at most. The rest are on the website.
        let did = Self.did.filter { tags?.contains($0.0) == true }.prefix(2).map(\.1)
        if !did.isEmpty { words += [.app("I"), .mine(did.joined(separator: " and ") + ".")] }
        return words
    }
}

struct FloorReply: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case comment
        case postComment = "post_comment"
        case callout
        case calloutReply = "callout_reply"
    }
    var kind: Kind
    var id: UUID
    var by: UUID
    var name: String
    var photo: String?
    var body: String
    var reason: String?
    /// The callout this answers.
    var under: UUID?
    var at: Date

    var sentence: [Phrase] {
        guard kind == .callout else { return [.app(body)] }
        return [.app("I call this"), .mine(Callout(key: reason).label + ".")] + (body.isEmpty ? [] : [.app(body)])
    }
}

/// What one trader can call another's trade. The same list the website has.
enum Callout: String, CaseIterable {
    case goodLoss = "good_loss"
    case clean = "clean_execution"
    case late = "late_entry"
    case emotional = "emotional_trade"
    case big =
        "oversized"
    case movedStop = "moved_stop"
    case noWayOut = "no_invalidation"
    case wrongSetup = "strategy_mismatch"
    case other

    init(key: String?) { self = key.flatMap(Callout.init) ?? .other }

    var label: String {
        switch self {
        case .goodLoss: "a good loss"
        case .clean: "clean"
        case .late: "a late entry"
        case .emotional: "an emotional trade"
        case .big: "oversized"
        case .movedStop: "a moved stop"
        case .noWayOut: "a trade with no way to be wrong"
        case .wrongSetup: "not your setup"
        case .other: "worth a second look"
        }
    }
}

struct FloorThread: Codable, Equatable {
    var item: FloorItem
    var replies: [FloorReply]

    /// Oldest first, with each answer right under the callout it answers.
    static func order(_ replies: [FloorReply]) -> [FloorReply] {
        let answers = Dictionary(grouping: replies.filter { $0.under != nil }, by: { $0.under! })
        return replies.filter { $0.under == nil }.flatMap { [$0] + (answers[$0.id] ?? []) }
    }
}

struct FloorPerson: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var bio = ""
    var photo: String?
    var markets: [String] = []
    var following = false
    var followsMe = false
    var blocked = false
    var followers: Int?
    /// How many they follow.
    var follows: Int?
    /// Shared trades that were in the plan, out of those where the trader said.
    var planned: Int?
    var judged: Int?

    /// Only people who follow each other can write to each other.
    var canWrite: Bool { following && followsMe && !blocked }
}

struct FloorMe: Codable, Equatable {
    var id: UUID
    var name: String
    var bio = ""
    var photo: String?
    var markets: [String] = []
    /// Which version of the Floor's rules they signed. Zero for none.
    var signed = 0
}

struct FloorMessage: Codable, Identifiable, Equatable {
    var id: UUID
    var by: UUID
    var name: String
    var body: String
    var at: Date
}

struct FloorChat: Codable, Identifiable, Equatable {
    struct Who: Codable, Equatable, Identifiable {
        var id: UUID
        var name: String
        var photo: String?
    }
    var id: UUID
    var group: Bool
    /// This trader made the group, so they can take people out of it.
    var mine = false
    var title: String
    var people: [Who]
    var at: Date
    var last: FloorMessage?

    var photo: String? { group ? nil : people.first?.photo }
    var name: String { group ? title : people.first?.name ?? "someone who left" }
}

enum ReportReason: String, CaseIterable {
    case hateful, harassing, sexual, selling, other
    var label: String {
        switch self {
        case .hateful: "threatening or hateful"
        case .harassing: "harassing someone"
        case .sexual: "sexual"
        case .selling: "selling something"
        case .other: "wrong some other way"
        }
    }
}

/// Something that can be reported. The names are the database's.
struct Reported: Hashable {
    enum Kind: String {
        case trade, post, comment
        case postComment = "post_comment"
        case callout
        case calloutReply = "callout_reply"
        case message,
            person, strategy, backtest, need, resource
    }
    var kind: Kind
    var id: UUID
    var by: UUID
    var name: String

    init(_ kind: Kind, _ id: UUID, by: UUID, name: String) {
        self.kind = kind
        self.id = id
        self.by = by
        self.name = name
    }
    init(_ item: FloorItem) { self.init(item.kind == .trade ? .trade : .post, item.id, by: item.by, name: item.name) }
    init(_ reply: FloorReply) {
        self.init(Kind(rawValue: reply.kind.rawValue)!, reply.id, by: reply.by, name: reply.name)
    }
}

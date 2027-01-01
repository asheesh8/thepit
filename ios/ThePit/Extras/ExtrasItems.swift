import Foundation

/// Something a trader asked the app to do.
struct Need: Codable, Identifiable, Equatable {
    /// The names are the database's.
    enum Status: String, Codable, CaseIterable {
        case open, planned, building, shipped, declined
        var label: String {
            switch self {
            case .open: "waiting"
            case .planned: "planned"
            case .building: "being built"
            case .shipped: "built"
            case .declined: "not now"
            }
        }
    }
    enum Shelf: String, CaseIterable {
        case wanted = "Wanted", built = "Built", notNow = "Not now"
        func holds(_ status: Status) -> Bool {
            switch status {
            case .open, .planned, .building: self == .wanted
            case .shipped: self == .built
            case .declined: self == .notNow
            }
        }
    }

    static let longestTitle = 100, longestDetails = 1000

    var id: UUID
    var by: UUID
    var name: String
    var title: String
    var details = ""
    var status = Status.open
    var at: Date
    var votes = 0
    /// This trader wants it too.
    var mine = false

    /// Requests that look like the one being written: they share a longer word with it. At most two.
    static func like(_ text: String, in needs: [Need]) -> [Need] {
        func words(_ text: String) -> Set<String> { Set(text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 3 && !common.contains($0) }) }
        let asked = words(text)
        guard !asked.isEmpty else { return [] }
        return Array(needs.map { ($0, words($0.title).intersection(asked).count) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(2).map(\.0))
    }
    private static let common: Set<String> = ["trade", "trades", "trading", "trader", "traders", "need", "want", "that", "this", "with", "when", "from", "have", "make", "more", "able", "would", "could", "show", "into", "them", "they", "your", "journal"]
}

struct NeedsList: Codable, Equatable {
    /// This trader runs the app, so they can change what happens to a request.
    var owner = false
    var needs: [Need] = []
}

/// A video, book or page that shaped how somebody trades.
struct ShelfLink: Codable, Identifiable, Equatable {
    /// The names are the database's.
    enum Category: String, Codable, CaseIterable {
        case mentorship, psychology, strategy, tools, other
        var label: String {
            switch self {
            case .mentorship: "a teacher"
            case .psychology: "my head"
            case .strategy: "a strategy"
            case .tools: "a tool"
            case .other: "something else"
            }
        }
        /// Under the link on somebody's list.
        var tag: String {
            switch self {
            case .mentorship: "Teacher"
            case .psychology: "Psychology"
            case .strategy: "Strategy"
            case .tools: "Tool"
            case .other: "Other"
            }
        }
    }

    static let longestTitle = 100

    var id: UUID
    var title: String
    var url: String
    var category = Category.other

    var address: URL? { Self.address(url) }
    /// Where it goes, said before anyone taps it.
    var place: String { address?.host().map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? "" }

    /// A web address, with https put in front when it was left off. Nil for anything that isn't one.
    static func address(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 500, !text.contains(where: { $0.isWhitespace || "\"'<>\\".contains($0) }) else { return nil }
        let whole = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: whole), ["http", "https"].contains(url.scheme?.lowercased()), url.user() == nil, url.password() == nil,
              let host = url.host(), host.wholeMatch(of: #/[A-Za-z0-9.-]+\.[A-Za-z0-9-]{2,}/#) != nil else { return nil }
        return url
    }
}

/// What a profile says beyond trades.
struct ProfileExtras: Codable, Equatable {
    var why = ""
    var links: [ShelfLink] = []
}

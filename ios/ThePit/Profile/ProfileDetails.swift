import Foundation

/// What somebody's page says beyond their trades. Either part can be empty.
struct ProfileDetails: Codable, Equatable {
    /// Finishes the sentence "I do this …".
    var why = ""
    var links: [ResourceLink] = []
}

/// A video, book or page that shaped how somebody trades.
struct ResourceLink: Codable, Identifiable, Equatable {
    /// The server's limits too.
    static let longestTitle = 100
    static let longestAddress = 500

    var id: UUID
    var title: String
    /// Kept as text, because the website once took things that aren't web addresses. Open `webAddress` instead.
    var address: String
    var category = Category.other

    /// The server's names.
    private enum CodingKeys: String, CodingKey {
        case id, title, category
        case address = "url"
    }

    /// The names are the database's.
    enum Category: String, Codable, CaseIterable {
        case mentorship, psychology, strategy, tools, other

        /// Over the link on somebody's list.
        var label: String {
            switch self {
            case .mentorship: "Teacher"
            case .psychology: "Psychology"
            case .strategy: "Strategy"
            case .tools: "Tool"
            case .other: "Other"
            }
        }

        /// Finishes the sentence "Trading in the Zone is …".
        var answer: String {
            switch self {
            case .mentorship: "a teacher"
            case .psychology: "my head"
            case .strategy: "a strategy"
            case .tools: "a tool"
            case .other: "something else"
            }
        }
    }

    var webAddress: URL? { Self.webAddress(from: address) }

    /// The site it goes to, so that nobody is surprised by where a tap takes them.
    var siteName: String { Self.siteName(of: address) }
}

// MARK: Web addresses

extension ResourceLink {
    /// What somebody typed as a web address, with https put in front if they left it off. Nil for anything else.
    /// The database has the same rule, so a link that gets past this one still isn't saved.
    static func webAddress(from typed: String) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= longestAddress, !text.contains(where: isNeverInAnAddress) else { return nil }
        let withScheme = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: withScheme), isWebPage(url) else { return nil }
        return url
    }

    static func siteName(of address: String) -> String {
        guard let host = webAddress(from: address)?.host() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Characters that could end an address early on the website, where it is written into the page.
    private static func isNeverInAnAddress(_ character: Character) -> Bool {
        character.isWhitespace || "\"'<>\\".contains(character)
    }

    private static func isWebPage(_ url: URL) -> Bool {
        let isWebScheme = ["http", "https"].contains(url.scheme?.lowercased())
        // "https://bank.example@other.example" looks like the first site and opens the second.
        let hidesItsSite = url.user() != nil || url.password() != nil
        let hasRealHost = url.host()?.wholeMatch(of: #/[A-Za-z0-9.-]+\.[A-Za-z0-9-]{2,}/#) != nil
        return isWebScheme && !hidesItsSite && hasRealHost
    }
}

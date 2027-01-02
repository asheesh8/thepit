import Foundation

extension PitBoss {
    /// What Pit Boss can be asked about: one trade, or one closed day.
    enum Subject: Hashable {
        case trade(UUID)
        case day(TradingDay)

        /// The name its answer is saved under.
        var key: String {
            switch self {
            case .trade(let id): "trade \(id.key)"
            case .day(let day): "day \(day.key)"
            }
        }

        /// The word the server knows it by.
        var kind: String {
            switch self {
            case .trade: "trade"
            case .day: "day"
            }
        }
    }

    /// What the server sends back. The property names are the server's.
    struct Answer: Decodable {
        var text: String
        var parts: Parts?
    }

    /// An answer, kept with the words it was about.
    struct Critique: Codable, Equatable {
        /// What was sent, so the answer can always be read beside it.
        var words: String
        var text: String
        var answeredAt: Date
        /// Nil when the reply is no critique, such as when the trader needs kind words instead.
        /// Then `text` is all there is.
        var parts: Parts?

        var paragraphs: [String] { text.paragraphsWithoutMarks }

        /// The first sentence and everything after it, for a page that says the first one larger.
        /// No opening when the first sentence is too long to read as a headline.
        var openingAndRest: (opening: String?, rest: String) {
            let all = paragraphs.joined(separator: "\n\n")
            let firstSentence = all.prefixMatch(of: #/[^\n]+?(?:[.!?]+(?=\s|$)|(?=\n|$))/#)?.output ?? ""
            guard !firstSentence.isEmpty, firstSentence.count <= 80 else { return (nil, all) }
            let rest = all.dropFirst(firstSentence.count).trimmingCharacters(in: .whitespacesAndNewlines)
            return (String(firstSentence), rest)
        }
    }

    /// A critique in the parts the server names. The app never works them out from the text.
    struct Parts: Codable, Equatable {
        var verdict: String
        var happened: String
        /// Nil when there was nothing to praise.
        var right: String?
        var next: String

        /// The one thing to do differently, as plain text.
        var nextTime: String { next.onOneLine }

        /// Why it says so. Each opens on its own page. One with nothing in it is left out.
        var reasons: [Reason] {
            let all = [
                Reason(label: "What happened", text: happened.onOneLine),
                Reason(label: "What you did right", text: (right ?? "").onOneLine),
            ]
            return all.filter { !$0.text.isEmpty }
        }
    }

    struct Reason: Equatable {
        let label: String
        let text: String
    }
}

private extension String {
    /// An AI sometimes writes Markdown around its words. The app shows plain text, so the marks go.
    var paragraphsWithoutMarks: [String] {
        let withoutEmphasis = replacing(#/[*`]+/#, with: "")
        let headingMarks = CharacterSet(charactersIn: "# \t")
        return
            withoutEmphasis
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: headingMarks) }
            .filter { !$0.isEmpty }
    }

    var onOneLine: String { paragraphsWithoutMarks.joined(separator: " ") }
}

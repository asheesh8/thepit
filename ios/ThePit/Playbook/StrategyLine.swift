import SwiftUI

// MARK: Words

extension Strategy.Line {
    /// How the line starts when it is read.
    var start: String {
        switch self {
        case .setup: "I wait for"
        case .entry: "I get in when"
        case .stop: "My stop goes"
        case .target: "I take profit at"
        case .risk: "I risk"
        case .mistakes: "I ruin it by"
        case .avoid: "I leave it alone when"
        case .market: "I trade it on"
        case .timeframes: "I read it on"
        case .notes: "I also know"
        case .mantra: "I tell myself"
        }
    }

    var question: String {
        switch self {
        case .setup: "What has to be there first?"
        case .entry: "What exactly gets me in?"
        case .stop: "Where am I wrong?"
        case .target: "Where do I get paid?"
        case .risk: "How much, and how many tries?"
        case .mistakes: "How do I usually spoil this one?"
        case .avoid: "When is it not worth taking?"
        case .market: "Which markets?"
        case .timeframes: "Which charts do I look at?"
        case .notes: "Anything else worth keeping?"
        case .mantra: "One line for when it gets hard."
        }
    }

    /// Ready words, so a line can be written with a thumb. They can be changed after.
    var ideas: [String] {
        switch self {
        case .setup:
            [
                "a sweep of Asia high", "a fair value gap that fails", "a 4-hour gap", "an opening range break",
                "a sweep of London low",
            ]
        case .entry:
            ["the 5-minute closes back inside", "price comes back to the gap", "the 5-minute breaks structure"]
        case .stop: ["past the sweep", "behind the gap", "behind the last swing"]
        case .target: ["the other side of the range", "twice my risk", "the next session high or low"]
        case .risk: ["$100 a trade", "one micro", "$100, two tries a day"]
        case .mistakes: ["getting in before the sweep", "moving my stop", "chasing it"]
        case .avoid: ["there’s big news coming", "I missed the first move", "I already lost twice"]
        case .market: ["MNQ", "MES", "MGC", "NQ", "ES"]
        case .timeframes: ["the 4-hour, then the 5-minute", "the 15-minute, then the 1-minute"]
        case .notes: []
        case .mantra: ["no sweep, no trade", "the next one owes me nothing"]
        }
    }
}

extension Strategy {
    /// One written line as it reads on a page: thin start, bold words. Text that is its own sentence, as most on the
    /// website is, gets a colon in front.
    func reading(_ line: Line) -> [[Phrase]] {
        let parts = (words[line] ?? "").split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        guard let first = parts.first else { return [] }
        let own =
            parts.count > 1
            || first.prefix(1) != first.prefix(1).lowercased() && first.dropFirst().first?.isLowercase == true
        return [[.app(line.start + (own ? ":" : "")), .mine(first.ended)]] + parts.dropFirst().map { [.mine($0.ended)] }
    }
}

struct StrategyLine: View {
    let strategy: Strategy
    let line: Strategy.Line
    var size: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(strategy.reading(line).enumerated()), id: \.offset) { Words($0.element, size: size) }
        }
    }
}

import Foundation

/// A setup the trader wrote down, in their own words. The same twelve things the website asks for.
struct Strategy: Codable, Identifiable, Equatable {
    /// Each line is one column in ThePit's strategies table.
    enum Line: String, Codable, CaseIterable, CodingKeyRepresentable {
        case setup = "setup_conditions"
        case entry = "entry_rules"
        case stop = "stop_rules"
        case target = "take_profit_rules"
        case risk = "risk_rules"
        case mistakes = "mistakes_to_avoid"
        case avoid = "invalidation_rules"
        case market, timeframes
        case notes = "example_notes"
        case mantra

        /// Asked when a strategy is written. The rest can be added later.
        static let asked: [Line] = [.setup, .entry, .stop, .target, .risk, .mistakes]
    }

    var id = UUID()
    var name = ""
    var words: [Line: String] = [:]
    /// Any trader on ThePit can read it and copy it.
    var shared = false
    /// The strategy this one was copied from.
    var copiedFrom: UUID?
    var at = Clock.now

    var written: [Line] { Line.allCases.filter { !(words[$0] ?? "").isEmpty } }

    mutating func write(_ text: String, _ line: Line) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        words[line] = text.isEmpty ? nil : text
    }
}

/// One trade on old charts. It never touches an account or a day's stop.
struct TestTrade: Codable, Identifiable, Equatable {
    var id = UUID()
    /// Nil only for one made on the website and never linked.
    var strategy: UUID?
    var at = Clock.now
    var side = Trade.Side.long
    var market = ""
    /// Dollars, as the website keeps it.
    var result: Double?
    /// The dollars in 1R. Tests from the website may not have it.
    var risk: Double?
    var note = ""
    var shared = false

    /// The result counted in what was risked.
    var multiple: Double? {
        guard let result, let risk, risk > 0 else { return nil }
        return result / risk
    }
}

/// What a run of tests showed, and the one thing to carry into the next run.
struct WriteUp: Codable, Identifiable, Equatable {
    var id = UUID()
    var strategy: UUID
    var title = ""
    var body = ""
    var tests: Int?
    var lesson = ""
    var next = ""
    var done = false
    var shared = false
    var at = Clock.now
}

/// What a strategy's trades or tests add up to.
struct Score: Equatable {
    var all = 0, won = 0, lost = 0
    /// Nil when some of them don't say what was risked.
    var multiple: Double?
    var dollars = 0.0

    /// With fewer than this, a good or bad run says little.
    static let enough = 20

    init(_ tests: [TestTrade]) {
        all = tests.count
        won = tests.filter { ($0.result ?? 0) > 0 }.count
        lost = tests.filter { ($0.result ?? 0) < 0 }.count
        dollars = tests.reduce(0) { $0 + ($1.result ?? 0) }
        let multiples = tests.compactMap(\.multiple)
        multiple = multiples.count == all && all > 0 ? multiples.reduce(0, +) : nil
    }

    init(_ trades: [Trade]) {
        all = trades.count
        won = trades.filter { $0.result > 0 }.count
        lost = trades.filter(\.lost).count
        dollars = Double(trades.net)
    }

    /// "up 6.5R", "down $120", "even"
    var net: String {
        let value = multiple ?? dollars
        let size = multiple.map { abs($0).inR } ?? Int(abs(dollars).rounded()).dollars
        if size == "0R" || size == "$0" { return "even" }
        return (value > 0 ? "up " : "down ") + size
    }

    /// The same as a figure: "+6.5R", "−$120", "0R"
    var sum: String {
        net == "even"
            ? multiple == nil ? "$0" : "0R"
            : net.replacingOccurrences(of: "up ", with: "+").replacingOccurrences(of: "down ", with: "−")
    }
}

extension Double {
    /// "2R", "1.5R"
    var inR: String {
        let tenths = (self * 10).rounded() / 10
        return (tenths == tenths.rounded() ? String(Int(tenths)) : String(tenths)) + "R"
    }
}

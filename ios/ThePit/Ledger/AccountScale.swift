import Foundation

/// An account from where it fails to where it passes.
struct AccountScale: Equatable {
    let fails: Int
    let now: Int
    /// The highest close, when the limit follows it and it is above the balance.
    let highest: Int?
    let passes: Int?

    /// Nil when the limit is a guess or has been reached: a scale would show it as a fact.
    init?(_ account: PropAccount) {
        guard let limit = account.limit, !account.failed else { return nil }
        fails = limit
        now = account.balance
        highest = account.rule.follows && account.mark > account.balance ? account.mark : nil
        // Without a known start, nobody can say at which balance it passes.
        passes = account.toTarget.flatMap { $0 > 0 ? account.balance + $0 : nil }
    }

    /// The right end of the scale.
    var end: Int { max(passes ?? 0, highest ?? now, now) }

    /// One tick for every 100 dollars, or more when that would be too many to see.
    var step: Int {
        let steps = [100, 250, 500, 1000, 2500, 5000]
        return steps.first { (end - fails) / $0 <= 50 } ?? 10_000
    }

    /// The round amounts that get a tick.
    var ticks: [Int] {
        let first = Int((Double(fails) / Double(step)).rounded(.up)) * step
        return Array(stride(from: first, through: end, by: step))
    }

    /// Where an amount stands, from 0 at the left to 1 at the right.
    func place(_ dollars: Int) -> Double {
        min(1, max(0, Double(dollars - fails) / Double(max(end - fails, 1))))
    }

    var spoken: String {
        var words = "It fails at \(fails.balance) and is at \(now.balance)."
        if let highest { words += " Its highest was \(highest.balance)." }
        if let passes { words += " It passes at \(passes.balance)." }
        return words
    }
}

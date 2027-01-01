import Foundation

/// A day's trades as steps down and up from even, and where my stop was.
struct DaySteps {
    struct Step {
        let trade: Trade
        /// What the day stood at before this trade, and after it.
        let from: Int
        let to: Int
    }

    let steps: [Step]
    /// What I said I'd stop at, in dollars below even.
    let stop: Int?
    private let highest: Int
    private let lowest: Int

    init(_ trades: [Trade], stop: Int?) {
        var total = 0
        steps = trades.map { trade in
            let before = total
            total += trade.result
            return Step(trade: trade, from: before, to: total)
        }
        self.stop = stop
        highest = max(0, steps.map(\.to).max() ?? 0)
        lowest = min(0, steps.map(\.to).min() ?? 0, -(stop ?? 0))
    }

    /// 0 at the highest the day stood, 1 at the lowest it stood or could have.
    func place(_ dollars: Int) -> Double {
        Double(highest - dollars) / Double(max(1, highest - lowest))
    }

    var spoken: String {
        let results = steps.map(\.trade.result.signedDollars).joined(separator: ", ")
        let total = "I ended at \((steps.last?.to ?? 0).signedDollars)."
        return "\(results). \(total)" + (stop.map { " My stop was \($0.dollars)." } ?? "")
    }
}

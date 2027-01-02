import Foundation

/// Accounts whose rules were read on the firms' own help pages on January 1, 2027.
struct Plan: Identifiable, Equatable {
    var firm: String
    var name: String
    var start: Int
    var maxLoss: Int
    var rule: LimitRule
    var lock: Int?
    var target: Int?
    var dailyLoss: Int?
    var lineAfterPayout: Int?
    /// Said out loud when the firm's rule has a catch the sums leave out.
    var note: String?
    var id: String { firm + name }

    static let checked = "January 1, 2027"
    static let firms = ["Topstep", "Apex"]

    static let all: [Plan] = {
        var plans: [Plan] = []
        for (size, loss) in [(50, 2_000), (100, 3_000), (150, 4_500)] {
            plans.append(
                Plan(
                    firm: "Topstep",
                    name: "\(size)K Combine",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestClose,
                    lock: size * 1000,
                    target: size * 60
                )
            )
        }
        for (size, loss) in [(50, 2_000), (100, 3_000), (150, 4_500)] {
            plans.append(
                Plan(
                    firm: "Topstep",
                    name: "\(size)K Express Funded",
                    start: 0,
                    maxLoss: loss,
                    rule: .highestClose,
                    lock: 0,
                    lineAfterPayout: 0
                )
            )
        }
        let tradovate =
            "On Rithmic and WealthCharts the limit stops rising at the target. On Tradovate it never stops, so I keep it rising."
        for (size, loss, target, daily) in [
            (25, 1_000, 1_500, 500), (50, 2_000, 3_000, 1_000), (100, 3_000, 6_000, 1_500), (150, 4_000, 9_000, 2_000),
        ] {
            plans.append(
                Plan(
                    firm: "Apex",
                    name: "\(size)K end of day",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestClose,
                    target: target,
                    dailyLoss: daily,
                    note: tradovate
                )
            )
        }
        for (size, loss, target) in [(25, 1_000, 1_500), (50, 2_000, 3_000), (100, 3_000, 6_000), (150, 4_000, 9_000)] {
            plans.append(
                Plan(
                    firm: "Apex",
                    name: "\(size)K intraday",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestBalance,
                    target: target,
                    note: tradovate
                )
            )
        }
        return plans
    }()

    func account(balance: Int, highest: Int?) -> PropAccount {
        PropAccount(
            name: "\(firm) \(name)",
            start: start,
            maxLoss: maxLoss,
            rule: rule,
            lock: lock,
            target: target,
            dailyLoss: dailyLoss,
            lineAfterPayout: lineAfterPayout,
            rulesChecked: Self.checked,
            balance: balance,
            highest: highest
        )
    }
}

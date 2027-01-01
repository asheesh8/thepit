import Foundation

/// Eleven badges, worked out from the closed days and trades on this phone. They are for keeping one's word, never for
/// profit. Nothing is sent or saved, so nobody else sees them, and a second phone with the same journal has the same ones.
struct Badge: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        // Limits kept come first, then closed days, then what was done in the moment.
        case kept5, kept20, kept50, closed1, closed20, closed100, walked3, satOut3, plan20, didIt10, notes50

        var goal: Int {
            switch self {
            case .closed1: 1
            case .walked3, .satOut3: 3
            case .kept5: 5
            case .didIt10: 10
            case .kept20, .closed20, .plan20: 20
            case .kept50, .notes50: 50
            case .closed100: 100
            }
        }
        /// Follows the number.
        var words: String {
            switch self {
            case .kept5, .kept20: "days in a row inside my limits"
            case .kept50: "days inside my limits"
            case .closed1: "day closed"
            case .closed20, .closed100: "days closed"
            case .walked3: "walks after two losses"
            case .satOut3: "days I waited and it never came"
            case .plan20: "trades in a row in my plan"
            case .didIt10: "times I did what I told myself"
            case .notes50: "notes to the next day’s me"
            }
        }
    }

    var kind: Kind
    /// How far along it is now. Never more than the goal.
    var have: Int
    /// The day it was earned. It stays earned after a bad day.
    var earned: TradingDay?

    var id: Kind { kind }
    var isEarned: Bool { earned != nil }
    var amount: Double { isEarned ? 1 : Double(have) / Double(kind.goal) }

    static func all(_ book: Ledger.Book) -> [Badge] {
        let days = book.closings.sorted { $0.day < $1.day }
        let byDay = Dictionary(grouping: book.trades.sorted { $0.at < $1.at }, by: \.day)
        let inside = days.map { ($0.day, $0.keptLimits) }
        func badge(_ kind: Kind, _ steps: [(TradingDay, Bool)], inARow: Bool = false) -> Badge {
            var have = 0
            for (day, yes) in steps {
                if yes { have += 1 } else if inARow { have = 0 }
                if have == kind.goal { return Badge(kind: kind, have: have, earned: day) }
            }
            return Badge(kind: kind, have: have)
        }
        return Kind.allCases.map { kind in
            switch kind {
            case .kept5, .kept20: badge(kind, inside, inARow: true)
            case .kept50: badge(kind, inside)
            case .closed1, .closed20, .closed100: badge(kind, days.map { ($0.day, true) })
            case .walked3: badge(kind, days.map { ($0.day, walked(byDay[$0.day] ?? [])) })
            case .satOut3: badge(kind, days.map { ($0.day, !$0.traded && $0.waited == .never) })
            case .plan20: badge(kind, days.flatMap { day in (byDay[day.day] ?? []).map { (day.day, $0.inPlan) } }, inARow: true)
            case .didIt10: badge(kind, days.map { ($0.day, $0.goal == .did) })
            case .notes50: badge(kind, days.map { ($0.day, !$0.note.isEmpty) })
            }
        }
    }

    /// After the first two losses in a row they stayed away for 15 minutes, or for the rest of the day.
    private static func walked(_ trades: [Trade]) -> Bool {
        for i in trades.indices.dropFirst() where trades[i].lost && trades[i - 1].lost {
            return i + 1 == trades.count || trades[i + 1].at.timeIntervalSince(trades[i].at) >= 15 * 60
        }
        return false
    }
}

import Foundation

/// One of eleven badges for keeping one's word. None of them is for profit.
///
/// They are worked out from the closed days and trades on this phone each time. Nothing is saved or sent, so nobody
/// else sees them, and a second phone with the same journal shows the same ones.
struct Badge: Identifiable, Equatable {
    /// In the order they are shown: limits kept, then closed days, then what was done in the moment.
    enum Kind: String, CaseIterable {
        case keptLimits5InARow, keptLimits20InARow, keptLimits50
        case closed1, closed20, closed100
        case walkedAway3, satOut3, inPlan20InARow, didWhatISaid10, wroteNotes50
    }

    let kind: Kind
    /// How far along it is now. Never more than the goal.
    let count: Int
    /// The day it was earned. A bad day later doesn't take it away.
    var earnedOn: TradingDay?

    var id: Kind { kind }
    var isEarned: Bool { earnedOn != nil }
    /// From 0 to 1.
    var progress: Double { isEarned ? 1 : Double(count) / Double(kind.goal) }
}

extension Badge.Kind {
    var goal: Int {
        switch self {
        case .closed1: 1
        case .walkedAway3, .satOut3: 3
        case .keptLimits5InARow: 5
        case .didWhatISaid10: 10
        case .keptLimits20InARow, .closed20, .inPlan20InARow: 20
        case .keptLimits50, .wroteNotes50: 50
        case .closed100: 100
        }
    }

    /// Follows the goal: "5 days in a row inside my limits".
    var words: String {
        switch self {
        case .keptLimits5InARow, .keptLimits20InARow: "days in a row inside my limits"
        case .keptLimits50: "days inside my limits"
        case .closed1: "day closed"
        case .closed20, .closed100: "days closed"
        case .walkedAway3: "walks after two losses"
        case .satOut3: "days I waited and it never came"
        case .inPlan20InARow: "trades in a row in my plan"
        case .didWhatISaid10: "times I did what I told myself"
        case .wroteNotes50: "notes to the next day’s me"
        }
    }

    /// What it counts. Badges with the same one are steps of the same climb.
    fileprivate enum Counted {
        case limitsInARow, limits, closedDays, walks, waits, planInARow, promises, notes
    }

    fileprivate var counts: Counted {
        switch self {
        case .keptLimits5InARow, .keptLimits20InARow: .limitsInARow
        case .keptLimits50: .limits
        case .closed1, .closed20, .closed100: .closedDays
        case .walkedAway3: .walks
        case .satOut3: .waits
        case .inPlan20InARow: .planInARow
        case .didWhatISaid10: .promises
        case .wroteNotes50: .notes
        }
    }

    /// One miss starts the count again.
    fileprivate var isInARow: Bool {
        switch self {
        case .keptLimits5InARow, .keptLimits20InARow, .inPlan20InARow: true
        default: false
        }
    }
}

extension [Badge] {
    /// The ones to show as earned, newest first. Of two that count the same thing, only the higher one, because
    /// "20 days closed" already says "1 day closed".
    var highestEarned: [Badge] {
        let earned = filter(\.isEarned)
        return
            earned
            .filter { badge in
                !earned.contains { $0.kind.counts == badge.kind.counts && $0.kind.goal > badge.kind.goal }
            }
            .sorted { first, second in
                guard let firstDay = first.earnedOn, let secondDay = second.earnedOn else { return false }
                return firstDay > secondDay
            }
    }

    /// The one that is closest. Before any has begun, the easiest one.
    var next: Badge? {
        filter { !$0.isEarned }.max { first, second in
            if first.progress == second.progress { return first.kind.goal > second.kind.goal }
            return first.progress < second.progress
        }
    }
}

// MARK: Working them out

extension Badge {
    /// All eleven, earned or not.
    static func all(in book: Ledger.Book) -> [Badge] {
        let history = History(book)
        return Kind.allCases.map { kind in
            count(history.steps(for: kind), toward: kind)
        }
    }

    /// Goes through the steps from the oldest, and stops on the day the goal is reached.
    private static func count(_ steps: [Step], toward kind: Kind) -> Badge {
        var count = 0
        for step in steps {
            if step.counts {
                count += 1
            } else if kind.isInARow {
                count = 0
            }
            if count == kind.goal {
                return Badge(kind: kind, count: count, earnedOn: step.day)
            }
        }
        return Badge(kind: kind, count: count)
    }

    /// A day or a trade that either counts toward a badge or doesn't.
    private struct Step {
        let day: TradingDay
        let counts: Bool
    }

    /// The closed days and their trades, oldest first.
    private struct History {
        private let closings: [Closing]
        private let tradesByDay: [TradingDay: [Trade]]

        init(_ book: Ledger.Book) {
            closings = book.closings.sorted { $0.day < $1.day }
            tradesByDay = Dictionary(grouping: book.trades.sorted { $0.at < $1.at }, by: \.day)
        }

        func steps(for kind: Kind) -> [Step] {
            switch kind {
            case .keptLimits5InARow, .keptLimits20InARow, .keptLimits50: days { $0.keptLimits }
            case .closed1, .closed20, .closed100: days { _ in true }
            case .walkedAway3: days { walkedAway(on: $0.day) }
            case .satOut3: days { !$0.traded && $0.waited == .never }
            case .didWhatISaid10: days { $0.goal == .did }
            case .wroteNotes50: days { !$0.note.isEmpty }
            case .inPlan20InARow: trades { $0.inPlan }
            }
        }

        private func days(_ counts: (Closing) -> Bool) -> [Step] {
            closings.map { Step(day: $0.day, counts: counts($0)) }
        }

        /// Only trades on closed days, because a day can still change until it is closed.
        private func trades(_ counts: (Trade) -> Bool) -> [Step] {
            closings.flatMap { closing in
                trades(on: closing.day).map { Step(day: closing.day, counts: counts($0)) }
            }
        }

        private func trades(on day: TradingDay) -> [Trade] {
            tradesByDay[day] ?? []
        }

        /// After the first two losses in a row they stayed away for 15 minutes, or for the rest of the day.
        private func walkedAway(on day: TradingDay) -> Bool {
            let today = trades(on: day)
            let secondLoss = today.indices.dropFirst().first { today[$0].lost && today[$0 - 1].lost }
            guard let secondLoss else { return false }
            let next = secondLoss + 1
            guard next < today.count else { return true }
            let timeAway = today[next].at.timeIntervalSince(today[secondLoss].at)
            return timeAway >= 15 * 60
        }
    }
}

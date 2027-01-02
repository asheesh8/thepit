import SwiftUI

/// Once a week: the limit broken most, and one thing to change.
struct WeekView: View {
    private enum Step { case broke, change }
    let week: TradingDay
    @Environment(Pit.self) private var pit
    @Environment(Motion.self) private var motion: Motion?
    @State private var step = Step.broke
    @State private var broke: Closing.Kept?
    @State private var change = ""

    private var closings: [Closing] { week.week.compactMap { pit.ledger.closing($0) } }

    /// Most broken first.
    private var options: [(kept: Closing.Kept, days: Int)] {
        Closing.Kept.allCases.filter { $0 != .kept }.map { kept in
            (kept, closings.filter { $0.traded && $0.outcome == kept }.count)
        }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        switch step {
        case .broke:
            Asking(
                left: "Week of \(week.short)",
                cancel: { pit.page = .thisWeek },
                phrases: [.app("This week I mostly"), .blank],
                largest: 76
            ) {
                Tray(question: "What did you do most?") {
                    if closings.allSatisfy(\.keptLimits) {
                        Answer(label: "kept my limits", size: 34, height: 58) {
                            motion?.move()
                            broke = .kept
                            step = .change
                        }
                    }
                    ForEach(options, id: \.kept) { option in
                        Answer(
                            label: option.kept.label + (option.days > 0 ? ", \(option.days.of("day"))" : ""),
                            size: 32,
                            height: 56
                        ) {
                            motion?.move()
                            broke = option.kept
                            step = .change
                        }
                    }
                }
            }
        case .change:
            Asking(
                left: "",
                back: {
                    motion?.move()
                    step = .broke
                },
                cancel: { pit.page = .thisWeek },
                phrases: [.app("This week I mostly"), .mine((broke?.label ?? "") + ".")] + money + [
                    .app("Next week I change one thing:"), change.isEmpty ? .blank : .mine(change),
                ],
                largest: 48
            ) {
                Tray(question: "One thing, small enough to do every day.") {
                    Line(label: "The one change", text: $change, done: save)
                    Main(label: "Keep it", carries: false, action: save).disabled(
                        change.trimmingCharacters(in: .whitespaces).isEmpty
                    ).padding(.vertical, 12)
                }
            }
        }
    }

    /// Fees against payouts this month, if any were written down.
    private var money: [Phrase] {
        let items = pit.ledger.book.money.filter { $0.day.year == pit.day.year && $0.day.month == pit.day.month }
        let fees = items.filter { $0.kind == .fee }.reduce(0) { $0 + $1.amount },
            paid = items.filter { $0.kind == .payout }.reduce(0) { $0 + $1.amount }
        return fees == 0
            ? []
            : [.app("This month I paid"), .mine(fees.dollars), .app("in fees and was paid"), .mine(paid.dollars + ".")]
    }

    private func save() {
        let text = change.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        pit.ledger.keep(WeekNote(week: week, broke: broke == .kept ? nil : broke, change: text))
        pit.page = .thisWeek
    }
}

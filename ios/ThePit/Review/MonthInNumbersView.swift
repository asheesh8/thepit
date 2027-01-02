import SwiftUI

/// Everything Days counts, one tap away: the month's trades, my habit, and what my check-ins say.
struct MonthInNumbersView: View {
    /// Any day of the month.
    let day: TradingDay
    @Environment(Pit.self) private var pit

    private var trades: [Trade] {
        pit.ledger.book.trades.filter { $0.day.year == day.year && $0.day.month == day.month }
    }

    private var closings: [Closing] { pit.ledger.book.closings }

    var body: some View {
        Screen {
            BackBar(to: "Days") {
                pit.page = .tabs
            } trailing: {
            }
            PageTitle(text: "\(day.monthName) in numbers")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    totals
                    routine
                    BlockTitle(title: "What my check-ins say")
                    CheckInPatterns(checkIns: pit.store.signed, closings: closings, trades: pit.ledger.book.trades)
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }

    @ViewBuilder private var totals: some View {
        if trades.isEmpty {
            Block { NumbersLine([.app("I haven’t"), .mine("logged a trade"), .app("in \(day.monthName).")]) }
        } else {
            let sum = TradeTotals(trades)
            Block {
                FactsRow([
                    Fact(name: "Result", value: sum.result.signedDollars),
                    Fact(name: "Won", value: "\(sum.won) of \(sum.all)"),
                    Fact(name: "In the plan", value: "\(sum.inPlan) of \(sum.all)"),
                ])
            }
        }
    }

    /// The habit I chose, and days in a row with both a check-in and a close.
    @ViewBuilder private var routine: some View {
        let streak = Pattern.streak(pit.store.signed, closings, today: pit.day)
        let habit = habitWords
        if habit != nil || streak > 1 {
            Block {
                if let habit { NumbersLine(habit) }
                if habit != nil, streak > 1 { Hair() }
                if streak > 1 { NumbersLine([.app("I’ve opened and closed"), .mine("\(streak) days in a row.")]) }
            }
        }
    }

    /// What I said about my habit this month, counted and not scored.
    private var habitWords: [Phrase]? {
        let answers = day.wholeMonth.compactMap { pit.checkIn(on: $0) }.filter { $0.habitAnswer != nil }
        guard let habit = answers.last?.habit else { return nil }

        let name = habit.name.lowercased()
        let before = answers.filter { $0.habitAnswer == .done }.count
        let after = answers.filter { $0.habitAnswer == .later }.count
        if before == 0, after == 0 { return nil }
        if before == 0 { return [.app("I planned \(name) for after trading on"), .mine(after.of("day") + ".")] }

        let first: [Phrase] = [
            .app("I got \(name) in before trading on"),
            .mine(before.of("day") + (after > 0 ? "," : ".")),
        ]
        return after == 0 ? first : first + [.app("and planned it for after on"), .mine("\(after).")]
    }
}

/// One counted sentence in a block.
struct NumbersLine: View {
    let phrases: [Phrase]

    init(_ phrases: [Phrase]) { self.phrases = phrases }

    var body: some View {
        Words(phrases, size: 22).padding(.horizontal, 14).padding(.vertical, 14)
    }
}

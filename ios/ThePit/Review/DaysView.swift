import SwiftUI

/// Days, under Journal: how often I kept my limits this month, and the month itself. Profit isn't on this page.
struct DaysView: View {
    @Environment(Pit.self) private var pit

    private var shown: TradingDay { pit.earlierMonth ?? pit.day }

    var body: some View {
        let month = JournalMonth(of: shown, closings: pit.ledger.book.closings)
        Screen {
            JournalTitle()
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block {
                        Words(sentence(month), size: 30)
                            .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 18)
                        Hair()
                        MonthGrid(month: month)
                    }
                    Block { rows(month) }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            if let day = pit.unclosed {
                BottomAction(label: "Close \(day.name)", symbol: "checkmark") { pit.page = .close(day) }
                Rule(faint: true)
            }
        }
    }

    private func sentence(_ month: JournalMonth) -> [Phrase] {
        if pit.ledger.book.closings.isEmpty { return [.app("I haven’t"), .mine("closed a day"), .app("yet.")] }
        if month.closed == 0 { return [.app("I haven’t"), .mine("closed a day"), .app("in \(month.name) yet.")] }
        return [
            .app("I kept my limits on"),
            .mine("\(month.kept) of \(month.closed.of("day"))"),
            .app("in \(month.name)."),
        ]
    }

    @ViewBuilder private func rows(_ month: JournalMonth) -> some View {
        if pit.ledger.book.closings.isEmpty {
            BlockRow(name: "Learn to journal") { pit.page = .learn }
        } else {
            BlockRow(name: "\(month.name) in numbers") { pit.page = .monthInNumbers(shown) }
            if pit.earlierMonth == nil {
                Hair()
                BlockRow(name: "This week") { pit.page = .thisWeek }
            }
        }
        if let before = monthBefore(month) {
            Hair()
            BlockRow(name: before.monthName) { pit.earlierMonth = before }
        }
        if pit.earlierMonth != nil {
            Hair()
            BlockRow(name: "Back to \(pit.day.monthName)") { pit.earlierMonth = nil }
        }
    }

    /// The last day of the month before, when anything was written in it or earlier.
    private func monthBefore(_ month: JournalMonth) -> TradingDay? {
        let first = month.days[0]
        let hasEarlier =
            pit.ledger.book.closings.contains { $0.day < first }
            || pit.store.signed.contains { $0.day < first }
        return hasEarlier ? first.previous : nil
    }
}

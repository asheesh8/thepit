import SwiftUI

/// The week in limits kept, one row a day, and the way back to earlier weeks.
struct ThisWeekView: View {
    @Environment(Pit.self) private var pit

    private var week: [TradingDay] { pit.earlier?.week ?? latest }

    /// This week, or last week while this one is still empty.
    private var latest: [TradingDay] {
        let current = pit.day.week
        let last = current[0].previous.week
        return !current.contains(where: pit.hasWriting) && last.contains(where: pit.hasWriting) ? last : current
    }

    /// The Monday of a finished week with no note yet.
    private var unfinished: TradingDay? {
        let current = pit.day.week
        let done = pit.ledger.closing(current[4]) != nil ? current : current[0].previous.week
        let hasClosings = done.contains { pit.ledger.closing($0) != nil }
        let hasNote = pit.ledger.book.weeks.contains { $0.week == done[0] }
        return hasClosings && !hasNote ? done[0] : nil
    }

    var body: some View {
        Screen {
            BackBar(to: "Days") {
                pit.show(.days)
            } trailing: {
            }
            PageTitle(text: week == pit.day.week ? "This week" : "Week of \(week[0].short)")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block {
                        Words(sentence, size: 30).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 18)
                        ForEach(week, id: \.self) { day in
                            Hair()
                            row(day)
                        }
                    }
                    otherWeeks
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            // Only on the week it finishes: on an older week the button would open a different one.
            if let unfinished, unfinished == week[0] {
                PanelButton(label: "Finish the week") { pit.page = .week(unfinished) }.padding(.bottom, 4)
            }
        }
    }

    private var sentence: [Phrase] {
        let closings = week.compactMap { pit.ledger.closing($0) }
        guard !closings.isEmpty else {
            return [.app("I haven’t"), .mine("closed a day"), .app(week == pit.day.week ? "this week." : "that week.")]
        }
        let kept = closings.filter(\.keptLimits).count
        return [.app("I kept my limits on"), .mine("\(kept) of \(closings.count.of("day")).")]
    }

    private func row(_ day: TradingDay) -> some View {
        let isWritten = pit.hasWriting(on: day)
        let words = outcome(day)
        return Button {
            pit.page = .day(day)
        } label: {
            WeekRow(
                day: day.name,
                outcome: words,
                broke: pit.ledger.closing(day)?.keptLimits == false,
                opens: isWritten
            )
        }
        .buttonStyle(Pressed())
        .disabled(!isWritten)
        .accessibilityLabel("\(day.name), \(words.isEmpty ? "not yet" : words)")
    }

    private func outcome(_ day: TradingDay) -> String {
        if let closing = pit.ledger.closing(day) {
            return closing.traded ? closing.outcome?.label ?? "" : "didn’t need a trade"
        }
        if day > pit.day { return "" }
        if day == pit.day { return "still open" }
        return pit.checkIn(on: day) == nil ? "nothing written" : "never closed it"
    }

    /// Earlier weeks, one at a time.
    @ViewBuilder private var otherWeeks: some View {
        let hasEarlier = pit.ledger.book.closings.contains { $0.day < week[0] }
        if hasEarlier || pit.earlier != nil {
            Block {
                if hasEarlier {
                    BlockRow(name: "Week before") { pit.earlier = week[0].previous.week[0] }
                }
                if pit.earlier != nil {
                    if hasEarlier { Hair() }
                    BlockRow(name: "Back to now") { pit.earlier = nil }
                }
            }
        }
    }
}

/// "Wednesday", and how it went. Red only when a limit broke.
private struct WeekRow: View {
    let day: String
    let outcome: String
    let broke: Bool
    let opens: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 10) {
            layout {
                Text(day)
                    .font(.custom(PitFont.regular, size: 19, relativeTo: .body))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(outcome).font(.pitLabel(17)).foregroundStyle(broke ? Color.mark : .soft)
            }
            if opens {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
        }
        .foregroundStyle(opens ? Color.ink : .soft)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

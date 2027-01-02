import SwiftUI

/// A month of trading days. A solid square is a day I kept my limits, a red outlined one a day I broke them,
/// and a dash a day I didn't trade.
struct MonthGrid: View {
    let month: JournalMonth
    @Environment(Pit.self) private var pit

    var body: some View {
        // Plain rows, not a lazy grid: on an iPhone SE the lazy one was taller than the block around it.
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(["Mon", "Tue", "Wed", "Thu", "Fri"], id: \.self) { name in weekday(name) }
            }
            ForEach(month.weeks, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(week.indices, id: \.self) { index in
                        if let day = week[index] { square(day) } else { DaySquare.empty }
                    }
                }
            }
        }
        // The last square's own line is under the block's edge.
        .clipped()
    }

    private func weekday(_ name: String) -> some View {
        Text(name)
            .font(.custom(PitFont.medium, size: 13, relativeTo: .caption))
            .foregroundStyle(Color.soft)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
    }

    /// Only a day with something written in it opens.
    @ViewBuilder private func square(_ day: TradingDay) -> some View {
        let mark = month.mark(day)
        let isWritten = pit.hasWriting(on: day)
        let picture = DaySquare(day: day, mark: mark, isWritten: isWritten, isToday: day == pit.day)
        if isWritten {
            Button {
                pit.page = .day(day)
            } label: {
                picture
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("\(day.nameAndDate), \(spoken(mark, day))")
        } else {
            picture.accessibilityElement().accessibilityLabel("\(day.nameAndDate), nothing written")
        }
    }

    private func spoken(_ mark: JournalMonth.Mark?, _ day: TradingDay) -> String {
        switch mark {
        case .kept: "kept my limits"
        case .broke: "broke my limits"
        case .noTrade: "didn’t trade"
        case nil: day == pit.day ? "still open" : "never closed"
        }
    }
}

/// One day in the month: its number, and a mark once it is closed.
private struct DaySquare: View {
    let day: TradingDay
    let mark: JournalMonth.Mark?
    let isWritten: Bool
    let isToday: Bool

    static var empty: some View { Color.clear.frame(height: height).modifier(Edges()).accessibilityHidden(true) }
    private static let height: CGFloat = 57

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Text("\(day.day)")
                    .font(isWritten ? .pitButton(17) : .custom(PitFont.regular, size: 17, relativeTo: .body))
                    .foregroundStyle(isWritten ? Color.ink : .soft)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 2)
                picture.frame(width: 12, height: 12).padding(.top, 3)
            }
            if mark == .broke {
                Text("Broke")
                    .font(.custom(PitFont.medium, size: 13, relativeTo: .caption))
                    .foregroundStyle(Color.mark)
                    .lineLimit(1).minimumScaleFactor(0.5)
            }
        }
        .padding(.horizontal, 8).padding(.top, 7)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .modifier(Edges())
        .overlay { if isToday { Rectangle().strokeBorder(Color.ink, lineWidth: 2) } }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var picture: some View {
        switch mark {
        case .kept: Color.ink
        case .broke: Rectangle().strokeBorder(Color.mark, lineWidth: 2)
        case .noTrade: Color.ink.frame(height: 3)
        case nil: Color.clear
        }
    }
}

/// The thin lines between squares: one above, one to the right.
private struct Edges: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) { Color.line.frame(height: 1) }
            .overlay(alignment: .trailing) { Color.line.frame(width: 1) }
    }
}

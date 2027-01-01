import SwiftUI

/// The eleven badges: the earned ones first, then how far along the others are.
struct BadgesPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize
    /// The bars grow once the page has arrived.
    @State private var hasArrived = false

    var body: some View {
        let badges = Badge.all(in: pit.ledger.book)
        Screen {
            BackBar(to: pit.profileWayBackName, back: { pit.leaveProfilePage() }) { EmptyView() }
            TitleBar(title: "Badges") { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(introduction(to: badges))
                        .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24).padding(.bottom, 14)
                    Hair()
                    grid(of: earnedFirst(badges))
                }
            }
        } panel: {}
        .task {
            // If the page closes during the wait, showing the bars early does no harm.
            try? await Task.sleep(for: .milliseconds(150))
            hasArrived = true
        }
    }

    private func introduction(to badges: [Badge]) -> String {
        let earnedCount = badges.filter(\.isEarned).count
        let start = earnedCount == 0
            ? "The first one is one closed day."
            : "\(earnedCount) of \(badges.count) earned."
        return "\(start) They’re for keeping my word, never for profit. Only I see them."
    }

    /// The newest earned one leads.
    private func earnedFirst(_ badges: [Badge]) -> [Badge] {
        let earned = badges.filter(\.isEarned).sorted { first, second in
            guard let firstDay = first.earnedOn, let secondDay = second.earnedOn else { return false }
            return firstDay > secondDay
        }
        return earned + badges.filter { !$0.isEarned }
    }

    /// Rows of a `Grid`, not a lazy grid, so that two badges side by side are equally tall.
    private func grid(of badges: [Badge]) -> some View {
        let columns = textSize.isAccessibilitySize ? 1 : 2
        let rowStarts = Array(stride(from: 0, to: badges.count, by: columns))
        return Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(rowStarts, id: \.self) { start in
                GridRow {
                    ForEach(badges[start..<min(start + columns, badges.count)]) { badge in
                        BadgeTile(badge: badge, showsProgress: hasArrived)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.ground)
    }
}

private struct BadgeTile: View {
    let badge: Badge
    let showsProgress: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(badge.kind.goal)")
                .font(badge.isEarned ? .pitBold(44) : .custom(PitFont.regular, fixedSize: 44))
                .tracking(-1.2)
                .frame(height: 42, alignment: .leading)
                .foregroundStyle(badge.isEarned ? Color.ink : Color.soft)
            Text(badge.kind.words)
                .font(.custom(PitFont.regular, size: 17, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 10)
            if let day = badge.earnedOn {
                earnedLine(day)
            } else {
                progressBar
                Text(progressWords).font(.pitLabel(14)).foregroundStyle(Color.soft)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.kind.goal) \(badge.kind.words). \(spokenProgress).")
    }

    private func earnedLine(_ day: TradingDay) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
            Text(day.short).font(.pitButton(15))
        }
    }

    private var progressBar: some View {
        let isShown = showsProgress || reduceMotion
        return Color.line
            .overlay {
                Color.ink.scaleEffect(x: isShown ? badge.progress : 0, anchor: .leading)
            }
            .frame(height: 6)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: showsProgress)
    }

    private var progressWords: String { "\(badge.count) of \(badge.kind.goal)" }

    private var spokenProgress: String {
        guard let day = badge.earnedOn else { return progressWords }
        return "Earned \(day.short)"
    }
}

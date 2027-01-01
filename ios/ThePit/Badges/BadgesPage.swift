import SwiftUI

/// The next badge, and the ones already earned. The rest are one tap away, so that the page stays short.
struct BadgesPage: View {
    @Environment(Pit.self) private var pit
    @State private var isShowingTheRest = false

    var body: some View {
        let badges = Badge.all(in: pit.ledger.book)
        let next = badges.next
        let rest = badges.filter { !$0.isEarned && $0 != next }
        Screen {
            if isShowingTheRest {
                BackBar(to: "Badges", back: { isShowingTheRest = false }) { EmptyView() }
                TitleBar(title: "More to earn") { EmptyView() }
            } else {
                BackBar(to: pit.profileWayBackName, back: { pit.leaveProfilePage() }) { EmptyView() }
                TitleBar(title: "Badges") { EmptyView() }
            }
            Hair()
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    if isShowingTheRest {
                        ForEach(rest) { ProgressBlock(badge: $0) }
                    } else {
                        if let next { ProgressBlock(badge: next, title: "Next one") }
                        EarnedBadges(badges: newestFirst(badges))
                        if !rest.isEmpty { restRow(rest.count) }
                    }
                }
                .padding(.vertical, 12)
            }
            // A new scroll view for each of the two, so that the second one starts at its top.
            .id(isShowingTheRest)
            .background(Color.ground)
        } panel: {}
    }

    private func restRow(_ count: Int) -> some View {
        Block {
            BlockRow(name: "\(count) more to earn") { isShowingTheRest = true }
        }
    }

    private func newestFirst(_ badges: [Badge]) -> [Badge] {
        badges.filter(\.isEarned).sorted { first, second in
            guard let firstDay = first.earnedOn, let secondDay = second.earnedOn else { return false }
            return firstDay > secondDay
        }
    }
}

/// One that isn't earned yet, with a bar for how far along it is.
private struct ProgressBlock: View {
    let badge: Badge
    var title: String?

    var body: some View {
        Block {
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    Text(title).font(.pitLabel(15)).foregroundStyle(Color.soft).padding(.bottom, 4)
                }
                (Text("\(badge.kind.goal) ").font(.custom(PitFont.bold, size: 26, relativeTo: .title2))
                    + Text(badge.kind.words))
                    .font(.custom(PitFont.regular, size: 26, relativeTo: .title2)).tracking(-0.5)
                    .fixedSize(horizontal: false, vertical: true)
                bar.padding(.top, 14)
                Text("\(badge.count) so far")
                    .font(.pitLabel(15)).foregroundStyle(Color.soft)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 14).padding(.vertical, 16)
        }
        .accessibilityElement(children: .combine)
    }

    private var bar: some View {
        Color.line
            .overlay { Color.ink.scaleEffect(x: badge.progress, anchor: .leading) }
            .frame(height: 6)
            .accessibilityHidden(true)
    }
}

private struct EarnedBadges: View {
    let badges: [Badge]
    @Environment(\.dynamicTypeSize) private var textSize

    /// Rows of a `Grid`, not a lazy grid, so that two badges side by side are equally tall.
    var body: some View {
        let columns = textSize.isAccessibilitySize ? 1 : 2
        let rowStarts = Array(stride(from: 0, to: badges.count, by: columns))
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(rowStarts, id: \.self) { start in
                GridRow {
                    ForEach(badges[start..<min(start + columns, badges.count)]) { badge in
                        tile(badge)
                    }
                    // The last one alone keeps to its own half.
                    if start + columns > badges.count { Color.clear }
                }
            }
        }
        .padding(.horizontal, 12)
    }

    private func tile(_ badge: Badge) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(badge.kind.goal)").font(.pitBold(46)).tracking(-1.2)
            Text(badge.kind.words)
                .font(.custom(PitFont.regular, size: 17, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 138, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.kind.goal) \(badge.kind.words). Earned \(badge.earnedOn?.short ?? "").")
    }
}

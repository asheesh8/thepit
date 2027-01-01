import SwiftUI

/// Eleven badges for keeping one's word. An earned one is filled in, and the others show how far along they are.
struct BadgesPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var filled = false

    var body: some View {
        let badges = Badge.all(pit.ledger.book), earned = badges.filter(\.isEarned).count
        // The newest one leads, or the first of the list when there is none yet.
        let newest = badges.filter(\.isEarned).max { $0.earned! < $1.earned! } ?? badges.first { $0.kind == .closed1 }!
        let rest = badges.filter { $0.kind != newest.kind }
        Screen {
            TopBar(left: "My badges") { Button("Done") { pit.page = pit.tab == .floor ? .tabs : .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Words(earned == 0 ? [.app("The first badge is"), .mine("one closed day.")] : [.app("I’ve earned"), .mine("\(earned) of \(badges.count)"), .app(badges.count == earned ? "badges. All of them." : "badges.")], size: 40)
                    Words([.app("They’re for keeping my word, never for profit. Only I see them.")], size: 19)
                    Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                        if textSize.isAccessibilitySize {
                            ForEach([newest] + rest) { badge in GridRow { tile(badge) } }
                        } else {
                            GridRow { tile(newest).gridCellColumns(2) }
                            ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in
                                GridRow { tile(rest[i]); if i + 1 < rest.count { tile(rest[i + 1]) } }
                            }
                        }
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {}
        .task { try? await Task.sleep(for: .milliseconds(150)); filled = true }
    }

    private func tile(_ badge: Badge) -> some View { BadgeTile(badge: badge, filled: filled) }
}

private struct BadgeTile: View {
    let badge: Badge
    let filled: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    private var state: String { badge.earned.map { "Earned \($0.short)" } ?? "\(badge.have) of \(badge.kind.goal)" }

    var body: some View {
        side(.ink, .card)
            .overlay(alignment: .bottomLeading) {
                if !badge.isEarned { Color.line.overlay { Color.ink.scaleEffect(x: filled || still ? badge.amount : 0, anchor: .leading) }.frame(height: 6) }
            }
            .overlay { side(.onInk, .on).mask { Filling(amount: badge.isEarned && (filled || still) ? 1 : 0) } }
            .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
            .animation(still ? nil : .easeOut(duration: 0.7), value: filled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(badge.kind.goal) \(badge.kind.words). \(state).")
    }

    private func side(_ ink: Color, _ paper: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(badge.kind.goal)").font(.pitBold(44)).tracking(-1.2).frame(height: 42, alignment: .leading)
            Text(badge.kind.words).font(.pitButton(17)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 10)
            Text(state).font(.pitLabel(14))
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 18)
        .frame(maxWidth: .infinity, minHeight: 136, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(ink).background(paper)
    }
}

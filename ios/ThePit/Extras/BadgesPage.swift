import SwiftUI

/// Eleven badges for keeping one's word: the earned ones first, then how far along the others are.
struct BadgesPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var here = false

    var body: some View {
        let badges = Badge.all(pit.ledger.book), earned = badges.filter(\.isEarned).sorted { $0.earned! > $1.earned! }
        let all = earned + badges.filter { !$0.isEarned }, across = textSize.isAccessibilitySize ? 1 : 2
        Screen {
            TopBar(left: "My badges") { Button("Done") { pit.page = pit.tab == .floor ? .tabs : .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 10) {
                        Words(earned.isEmpty ? [.app("The first badge is"), .mine("one closed day.")] : [.app("I’ve earned"), .mine("\(earned.count) of \(badges.count)"), .app("badges.")], size: 40)
                        Words([.app("They’re for keeping my word, never for profit. Only I see them.")], size: 19)
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                        ForEach(Array(stride(from: 0, to: all.count, by: across)), id: \.self) { i in
                            GridRow { ForEach(all[i..<min(i + across, all.count)]) { BadgeTile(badge: $0, here: here) } }
                        }
                    }
                    .padding(12).background(Color.ground)
                }
            }
        } panel: {}
        .task { try? await Task.sleep(for: .milliseconds(150)); here = true }
    }
}

private struct BadgeTile: View {
    let badge: Badge
    let here: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(badge.kind.goal)").font(badge.isEarned ? .pitBold(44) : .custom(PitFont.regular, fixedSize: 44)).tracking(-1.2).frame(height: 42, alignment: .leading)
                .foregroundStyle(badge.isEarned ? Color.ink : Color.soft)
            Text(badge.kind.words).font(.custom(PitFont.regular, size: 17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 10)
            if let day = badge.earned {
                HStack(spacing: 7) { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)); Text(day.short).font(.pitButton(15)) }
            } else {
                Color.line.overlay { Color.ink.scaleEffect(x: here || still ? badge.amount : 0, anchor: .leading) }.frame(height: 6)
                    .animation(still ? nil : .easeOut(duration: 0.7), value: here)
                Text("\(badge.have) of \(badge.kind.goal)").font(.pitLabel(14)).foregroundStyle(Color.soft)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.ink).background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.kind.goal) \(badge.kind.words). \(badge.earned.map { "Earned \($0.short)" } ?? "\(badge.have) of \(badge.kind.goal)").")
    }
}

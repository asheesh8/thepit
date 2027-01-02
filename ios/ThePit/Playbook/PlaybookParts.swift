import SwiftUI

/// Blocks on the ground, one under the other. Every page about strategies is this.
struct PlaybookGround<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { content }.padding(.vertical, 12).frame(
                maxWidth: .infinity,
                alignment: .leading
            )
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.ground)
        .overlay(alignment: .top) { Hair() }
    }
}

/// A page's name, under the way back. A strategy can have a long one, so it may take two lines.
struct PlaybookTitle: View {
    let name: String
    var note = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.pitBold(34)).tracking(-1).lineLimit(2).minimumScaleFactor(0.6).fixedSize(
                horizontal: false,
                vertical: true
            ).accessibilityAddTraits(.isHeader)
            if !note.isEmpty { Text(note).font(.pitLabel(15)).foregroundStyle(Color.soft) }
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.bottom, 12)
    }
}

/// Something worth knowing about the block above it.
struct PlaybookNote: View {
    let text: String
    var body: some View { Text(text).font(.pitLabel(15)).foregroundStyle(Color.soft).padding(.horizontal, 26) }
}

/// Plain words in a block, for a page with nothing on it yet.
struct PlaybookWords: View {
    let title: String
    let text: String
    var body: some View {
        Block {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.pitButton(21)).tracking(-0.3)
                Text(text).font(.custom(PitFont.regular, size: 18, relativeTo: .body))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Equal buttons side by side, for answers given many times in a row.
struct AnswerGrid: View {
    struct Choice: Identifiable {
        let label: String
        var on = false
        let action: () -> Void
        var id: String { label }
    }
    let rows: [[Choice]]
    var size: CGFloat = 24
    var height: CGFloat = 62
    @Environment(\.pitScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Color.panelLine.frame(height: 1) }
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { index, choice in
                        if index > 0 { Color.panelLine.frame(width: 1) }
                        Button(action: choice.action) {
                            Text(choice.label).font(.pitBold(size)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.6)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: max(44, height * scale))
                                .foregroundStyle(choice.on ? Color.onInk : .ink)
                                .background(choice.on ? Color.on : .card)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(Pressed())
                        .accessibilityAddTraits(choice.on ? .isSelected : [])
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .overlay { Rectangle().strokeBorder(Color.panelLine, lineWidth: 1).allowsHitTesting(false) }
    }
}

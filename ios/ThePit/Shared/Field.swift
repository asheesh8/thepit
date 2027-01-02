import SwiftUI

/// A box to type in, with what goes there written above it. The edge turns dark while it is being typed in.
struct Field<Input: View>: View {
    let label: String
    let active: Bool
    /// Something short about what was typed, such as how the name will look.
    var note = ""
    /// What is wrong with it, in place of the note. It stays in sight above the keyboard.
    var problem: String?
    /// Called when the box is tapped anywhere, not just on its words.
    let focus: () -> Void
    @ViewBuilder var input: Input

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.pitLabel(13)).foregroundStyle(Color.soft).accessibilityHidden(true)
            input
                .font(.custom(PitFont.regular, size: 20, relativeTo: .body)).tint(Color.mark)
                .frame(minHeight: 26)
                .accessibilityLabel(label)
            if let problem {
                Text(problem).font(.pitButton(15)).fixedSize(horizontal: false, vertical: true)
            } else if !note.isEmpty {
                Text(note).font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay {
            Rectangle().strokeBorder(active ? Color.ink : .line, lineWidth: 1.5).allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: focus)
    }
}

/// The top of an opened page that is made of blocks: the way back, then its name, and a line before the blocks start.
struct OpenedTop: View {
    let title: String
    let to: String
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BackBar(to: to, back: back) { EmptyView() }
            LargeTitle(text: title, size: 34).padding(.horizontal, 24).padding(.bottom, 12)
            Hair()
        }
        .foregroundStyle(Color.ink)
    }
}

/// A page's name when it may run over several lines, which stay close together at every text size.
struct LargeTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Words([.mine(text)], size: size).accessibilityAddTraits(.isHeader)
    }
}

/// A page that scrolls under its top bar. A thin line shows while it does, so cut words don't look like a fault.
struct ScrollUnderBar<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var isUnderBar = false

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: Bool.self) { page in
                page.frame(in: .scrollView).minY < -1
            } action: {
                isUnderBar = $0
            }
        }
        .overlay(alignment: .top) {
            Hair().opacity(isUnderBar ? 1 : 0)
        }
    }
}

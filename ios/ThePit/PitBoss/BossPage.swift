import SwiftUI

/// A page opened from a trade or a day: back at the top, what it is on paper, then blocks.
struct BossPage<Trailing: View, Content: View, Panel: View>: View {
    let to: String
    let back: () -> Void
    var note = ""
    /// None when there is nothing to put in a headline.
    var title: String?
    var titleSize: CGFloat = 34
    /// False while an answer that just came in is still arriving.
    var isTitleShown = true
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @ViewBuilder var panel: Panel

    var body: some View {
        Screen {
            BackBar(to: to, back: back) { trailing }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let title { headline(title) }
                    Hair()
                    VStack(alignment: .leading, spacing: 12) { content }.padding(.vertical, 12)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.ground)
        } panel: {
            panel
        }
    }

    private func headline(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !note.isEmpty {
                Text(note).font(.pitLabel(15)).foregroundStyle(Color.soft)
            }
            Words([.mine(title)], size: titleSize)
                .opacity(isTitleShown ? 1 : 0)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .background(Color.paper)
    }
}

extension BossPage where Trailing == EmptyView {
    /// A page with nothing at the top right.
    init(
        to: String,
        back: @escaping () -> Void,
        note: String = "",
        title: String?,
        @ViewBuilder content: () -> Content,
        @ViewBuilder panel: () -> Panel
    ) {
        self.init(
            to: to,
            back: back,
            note: note,
            title: title,
            trailing: { EmptyView() },
            content: content,
            panel: panel
        )
    }
}

/// Words in a block, with a bold label over them when they need one.
struct BossText: View {
    var label: String?
    var size: CGFloat
    let text: String

    init(_ text: String, label: String? = nil, size: CGFloat = 18) {
        self.text = text
        self.label = label
        self.size = size
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label {
                Text(label).font(.pitLabel(15)).foregroundStyle(Color.soft).accessibilityAddTraits(.isHeader)
            }
            Text(text).font(.custom(PitFont.regular, size: size, relativeTo: .body)).lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

/// Small print under a block.
struct BossNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.pitLabel(15))
            .foregroundStyle(Color.soft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 26)
    }
}

import SwiftUI

/// The tabs at the bottom of the panel, each a symbol over its word. The open one is solid and bold.
struct TabWords: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pit.tabs, id: \.self) { tab in
                Button {
                    pit.show(tab)
                } label: {
                    label(of: tab)
                }
                .buttonStyle(Pressed())
                .accessibilityAddTraits(pit.tab == tab ? .isSelected : [])
                .accessibilityIdentifier("tab \(tab.rawValue)")
                .accessibilityValue(hasNews(tab) ? "New messages" : "")
                // The words don't grow with the text size, so holding a tab shows it large, as in Apple's own bars.
                .accessibilityShowsLargeContentViewer {
                    SymbolPicture(symbol: tab.symbol, size: 28, isFilled: pit.tab == tab)
                    Text(tab.rawValue)
                }
            }
        }
    }

    private func hasNews(_ tab: Tab) -> Bool { tab == .chats && pit.tab != tab && pit.floor.hasNewChats }

    private func label(of tab: Tab) -> some View {
        let isOpen = pit.tab == tab
        return VStack(spacing: 3) {
            // Three people stand wider than the other pictures, so they are drawn smaller to weigh the same.
            SymbolPicture(symbol: tab.symbol, size: tab == .floor ? 16 : 20, isFilled: isOpen)
                .frame(height: 26)
                .overlay(alignment: .topTrailing) {
                    if hasNews(tab) {
                        Color.mark.frame(width: 8, height: 8).offset(x: 6, y: -1).accessibilityHidden(true)
                    }
                }
            Text(tab.rawValue)
                .font(isOpen ? .pitBold(12) : .custom(PitFont.medium, fixedSize: 12))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(isOpen ? Color.panelInk : .soft)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
    }

}

/// The top of a tab: its name, and the way to my own page from anywhere.
struct TabTitle<Extra: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var extra: Extra
    @Environment(Pit.self) private var pit

    var body: some View {
        TitleBar(title: title, note: note) {
            extra
                .font(.pitLabel(15))
                .foregroundStyle(Color.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // At the largest sizes it would be cut off beside the title, which doesn't grow either.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            NoticesBell()
            MyPageCorner()
        }
        .modifier(Arrives(part: .bar))
    }
}

/// The top of Journal, with the names of its three pages under it. A page can add its own button, such as a filter.
struct JournalTitle<Extra: View>: View {
    var note: String?
    @ViewBuilder var extra: Extra
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(spacing: 0) {
            TabTitle(title: "Journal", note: note) { extra }
            HStack(spacing: 24) {
                ForEach(JournalPart.allCases, id: \.self) { part in
                    let here = pit.journal == part
                    Button {
                        pit.show(part)
                    } label: {
                        Text(part.rawValue)
                            .font(here ? .pitBold(18) : .custom(PitFont.medium, fixedSize: 18))
                            .fixedSize()
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) { if here { Color.mark.frame(height: 3) } }
                            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed())
                    .accessibilityAddTraits(here ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 24)
            .modifier(Arrives(part: .bar))
        }
    }
}

extension JournalTitle where Extra == EmptyView {
    init(note: String? = nil) {
        self.init(note: note) { EmptyView() }
    }
}

/// The page, the panel, the tabs.
struct Screen<Top: View, Content: View, Panel: View>: View {
    @ViewBuilder var top: Top
    @ViewBuilder var content: Content
    @ViewBuilder var panel: Panel
    @Environment(Pit.self) private var pit

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                top
                if pit.ledger.saveFailed || pit.store.saveFailed {
                    Button {
                        pit.saveAgain()
                    } label: {
                        Text(
                            "This iPhone is full or locked, so the last thing you wrote isn’t saved. Tap to try again."
                        )
                        .font(.pitLabel(16)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
                        .padding(.vertical, 12)
                    }
                    .foregroundStyle(Color.panelInk).background(Color.panel).modifier(Marked(on: true))
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(
                    Arrives(part: .page)
                )
                Tray {
                    panel
                    TabWords()
                }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }
}

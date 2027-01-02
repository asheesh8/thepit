import SwiftUI

// The parts every page is made of. A page is a bar at the top on `paper`, blocks on `ground`, and one main action
// in the panel at the bottom.

/// The top of a tab's own page: its name, and on the right the bell and my photo.
struct TitleBar<Trailing: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { words }
                // The largest text sizes leave no room beside the title.
                VStack(alignment: .leading, spacing: 0) { words }
            }
            Spacer(minLength: 0)
            trailing
        }
        .foregroundStyle(Color.ink)
        .frame(minHeight: 52)
        .padding(.horizontal, 24)
    }

    @ViewBuilder private var words: some View {
        Text(title)
            .font(.pitBold(34))
            .tracking(-1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
        if let note {
            Text(note)
                .font(.pitLabel(16))
                .foregroundStyle(Color.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

/// The top of a page that was opened from another. It names the page it goes back to.
struct BackBar<Trailing: View>: View {
    let to: String
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Button(action: back) {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold)).accessibilityHidden(
                        true
                    )
                    Text(to).font(.pitButton(17)).lineLimit(1)
                }
            }
            .buttonStyle(Reach(.leading))
            .accessibilityLabel("Back to \(to)")
            Spacer(minLength: 12)
            trailing.font(.pitButton(17))
        }
        .foregroundStyle(Color.ink)
        .frame(minHeight: 44)
        .padding(.leading, 18).padding(.trailing, 24)
    }
}

/// The name of an opened page, under its way back.
struct PageTitle: View {
    let text: String
    /// Something short beside it, or under it when there is no room.
    var note: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) { words }
            VStack(alignment: .leading, spacing: 2) { words }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 12)
        .overlay(alignment: .bottom) { Hair() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var words: some View {
        Text(text).font(.pitBold(30)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6)
        if let note { Text(note).font(.pitLabel(16)).foregroundStyle(Color.soft).lineLimit(1) }
    }
}

/// Three squares. Remove, rename, report and block live here, away from the main action.
struct MoreMenu<Choices: View>: View {
    @ViewBuilder var choices: Choices

    var body: some View {
        Menu {
            choices
        } label: {
            HStack(spacing: 4) { ForEach(0..<3, id: \.self) { _ in Rectangle().frame(width: 4, height: 4) } }
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More")
    }
}

/// A thin line between parts.
struct Hair: View {
    var body: some View { Color.line.frame(height: 1).accessibilityHidden(true) }
}

/// A square block that stands on `ground`. Put a `Hair` between its parts.
struct Block<Content: View>: View {
    var marked = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Color.ink)
            .background(Color.card)
            .overlay {
                Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true)
            }
            .modifier(Marked(on: marked))
            .padding(.horizontal, 12)
    }
}

/// What a run of blocks is about, with something short at the right.
struct BlockTitle: View {
    let title: String
    var note = ""

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            Text(note)
        }
        .font(.pitLabel(15)).foregroundStyle(Color.soft)
        .padding(.horizontal, 14).padding(.top, 6)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

struct Fact: Identifiable {
    let name: String
    let value: String
    /// Said in red: outside the plan, or a limit broken.
    var warns = false
    var id: String { name }
}

/// Up to four facts side by side, each a small label over its value. One under the other at the largest text sizes.
struct FactsRow: View {
    let facts: [Fact]
    @Environment(\.dynamicTypeSize) private var type

    init(_ facts: [Fact]) { self.facts = facts }

    var body: some View {
        let layout =
            type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Array(facts.enumerated()), id: \.element.id) { index, fact in
                if index > 0 {
                    if type.isAccessibilitySize { Hair() } else { Color.line.frame(width: 1).accessibilityHidden(true) }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(fact.name).font(.pitLabel(13)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.8)
                    Text(fact.value).font(.pitButton(20)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(fact.warns ? Color.mark : .ink)
                }
                .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A row in a block. With an action it opens something and shows a chevron; without one it is only read.
struct BlockRow: View {
    /// The name over what it says, for words. Otherwise the value stands at the right.
    enum Style { case over, beside }
    let name: String
    /// A small outline in front of the name, as in Settings. Give it to every row of a block or to none.
    var symbol: Symbol?
    /// An account's size, such as "50K", in a tile in front of the name.
    var accountSize: String?
    /// Stands in the arrow's place when the row does something instead of opening a page, such as calling a helpline.
    var endSymbol: Symbol?
    var value = ""
    /// The value is the thing to notice, so it is bold ink. Only beside the name; over it, it always is.
    var strong = false
    var style = Style.beside
    /// The row is already inside a button, such as a photo picker, so it only needs the chevron.
    var opens = false
    var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let action {
            Button(action: action) { row }.buttonStyle(Pressed())
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            if let symbol {
                SymbolPicture(symbol: symbol, size: 20, grows: true).frame(minWidth: 32)
            }
            if let accountSize { AccountTile(label: accountSize).padding(.trailing, 2) }
            if style == .over {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.pitLabel(13)).foregroundStyle(Color.soft)
                    Text(value).font(.pitButton(19)).tracking(-0.2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let layout =
                    type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(name).font(.custom(PitFont.regular, size: 19, relativeTo: .body)).frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    if !value.isEmpty {
                        Text(value).font(strong ? .pitButton(17) : .pitLabel(17)).foregroundStyle(
                            strong ? Color.ink : .soft
                        )
                    }
                }
            }
            if let endSymbol {
                SymbolPicture(symbol: endSymbol, size: 20, grows: true)
            } else if action != nil || opens {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

/// A tab page's one action, on the panel: words, and a square button. The whole line can be tapped.
struct BottomAction: View {
    let label: String
    var symbol = "plus"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(label).font(.pitBold(27)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 12)
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.buttonInk)
                    .frame(width: 36, height: 36).background(Color.button).accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

/// A button on the panel of an opened page. Put a filled one first and at most one outlined one beside it, in an
/// HStack.
struct PanelButton: View {
    let label: String
    var symbol: Symbol?
    var filled = true
    /// Taller when it has to be hit without looking, such as answering a call.
    var height: CGFloat = 54
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { SymbolPicture(symbol: symbol, size: 19, grows: true) }
                Text(label).font(.pitButton(19)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundStyle(filled ? Color.buttonInk : .panelInk)
            .background(filled ? Color.button : .clear)
            .overlay { if !filled { Rectangle().strokeBorder(Color.panelInk, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

/// How far along a set of questions is. Ink, because getting further is not a warning.
struct Ticks: View {
    let done: Int
    let of: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(of, 0), id: \.self) { index in (index < done ? Color.ink : .line).frame(height: 4) }
        }
        .accessibilityElement()
        .accessibilityLabel("\(done) of \(of) answered")
    }
}

/// A square with a picture on it, and its words beside it. Red only for ending something, such as hanging up:
/// the red holds the picture, never the words.
struct SquareButton: View {
    let label: String
    let symbol: String
    var ends = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(
                    ends ? Color.card : .onInk
                )
                .frame(width: 54, height: 54).background(ends ? Color.mark : .on).accessibilityHidden(true)
                Text(label).font(.pitButton(19)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

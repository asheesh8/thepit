import SwiftUI

/// One post, as a square block. Every one has the same parts in the same order: who and when, the picture, what the
/// trade was, the words, then replies and props.
struct FloorRow: View {
    let item: FloorItem
    /// In the feed a tap opens it. On its own page it is already open.
    var opens = true
    /// Off on a page that is all one person's.
    var showsPerson = true
    /// Just to look at, before it is shared.
    var still = false
    /// On its own page, where the replies are counted under it.
    var callOut: (() -> Void)?
    @Environment(Pit.self) private var pit
    @State private var place = CGPoint.zero

    private var key: AnyHashable { AnyHashable(item.ref) }

    var body: some View {
        Block(marked: item.inPlan == false) {
            if showsPerson { person } else { kindAndDay }
            if opens {
                Button(action: open) { middle }.buttonStyle(Pressed()).accessibilityLabel(spoken).accessibilityHint(
                    "Opens it"
                )
            } else {
                middle.accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(
                    .isStaticText
                )
            }
            if !still {
                Hair()
                ending
            }
        }
        .onGeometryChange(for: CGPoint.self) {
            $0.frame(in: .global).origin
        } action: {
            place = $0
        }
        .opacity(opens && pit.floor.isLifted(key) ? 0 : 1)
    }

    private var person: some View {
        Button {
            pit.floor.open(.person(item.by))
        } label: {
            Byline(name: item.name, photo: item.photo, note: kind, at: item.at)
                .padding(.horizontal, 14).padding(.vertical, 11)
        }
        .buttonStyle(Pressed())
        .disabled(still)
    }

    private var kindAndDay: some View {
        HStack {
            Text(kind)
            Spacer(minLength: 8)
            Text(item.at.onTheFloor)
        }
        .font(.pitLabel(15)).foregroundStyle(Color.soft)
        .padding(.horizontal, 14).padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private func open() { pit.floor.open(.item(item.ref), lifting: key, from: place) }

    private var kind: String {
        item.kind == .post ? "Wrote a post" : item.practice == true ? "Shared a backtest" : "Shared a trade"
    }
    /// Only in the feed. Its own page has all of it.
    private var short: String? { opens ? item.beginning : nil }
    private var words: String { short ?? item.body }

    /// Read out as the sentence its trader would say.
    private var spoken: String {
        let said = item.kind == .trade ? item.sentence.map(\.text).joined(separator: " ") : ""
        return [
            said, words, item.next.map { $0.isEmpty ? "" : "Next time: \($0)" } ?? "",
            item.chart == nil ? "" : "With a picture.", short == nil ? "" : "Read it all",
        ].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var middle: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let chart = item.chart { Chart(url: chart, name: item.name, tallest: opens ? 440 : nil) }
            if item.kind == .trade { FloorTradeRow(item: item) }
            if !words.isEmpty || item.more != nil || item.next?.isEmpty == false {
                VStack(alignment: .leading, spacing: 8) {
                    if let more = item.more { Text(more).font(.pitLabel(15)).foregroundStyle(Color.soft) }
                    if !words.isEmpty {
                        Text(words).font(
                            .custom(
                                PitFont.regular,
                                size: item.kind == .post && item.body.count <= 90 ? 22 : 18,
                                relativeTo: .body
                            )
                        ).tracking(-0.1)
                    }
                    if let next = item.next, !next.isEmpty {
                        (Text("Next time: ").font(.pitButton(17))
                            + Text(next).font(.custom(PitFont.regular, size: 17, relativeTo: .body)))
                    }
                    if short != nil { Text("Read it all").font(.pitButton(16)) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.top, item.kind == .post && item.chart == nil ? 0 : 12).padding(
                    .bottom,
                    14
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var ending: some View {
        HStack(spacing: 0) {
            if opens {
                FootButton(symbol: .reply, words: count(item.replies), spoken: spokenReplies, action: open)
                footDivider
            } else if let callOut {
                FootButton(words: "Call it out", spoken: "Call it out", action: callOut)
                footDivider
            }
            FillButton(
                label: count(item.props),
                symbol: .props,
                spoken: spokenProps,
                on: item.mine,
                paper: .card,
                size: 16,
                height: 54,
                wide: true,
                selected: false,
                edge: false
            ) { pit.floor.props(item.ref) }
        }
        .padding(.trailing, 1).padding(.bottom, 1)
    }

    private var footDivider: some View {
        Color.line.frame(width: 1, height: 46).accessibilityHidden(true)
    }

    /// A zero beside every quiet post would only be noise.
    private func count(_ number: Int) -> String { number == 0 ? "" : "\(number)" }

    private var spokenReplies: String {
        switch item.replies {
        case 0: "Reply"
        case 1: "Reply, 1 reply"
        default: "Reply, \(item.replies) replies"
        }
    }

    private var spokenProps: String {
        let counted = item.props == 0 ? "Props" : "Props, \(item.props)"
        return item.mine ? counted + ", given" : counted
    }
}

/// A plain button in the foot of a post, beside Props.
private struct FootButton: View {
    var symbol: Symbol?
    let words: String
    let spoken: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SymbolAndWords(symbol: symbol, words: words)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// The trade in one row: what it was, whether it was in the plan, and how it ended.
private struct FloorTradeRow: View {
    let item: FloorItem
    @Environment(\.dynamicTypeSize) private var type

    private var hasWordsUnderIt: Bool {
        !item.body.isEmpty || item.more != nil || item.next?.isEmpty == false
    }

    var body: some View {
        // Side by side, the largest text sizes would leave a few letters on each line. There the result goes below.
        let isLarge = type.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        VStack(spacing: 0) {
            Hair()
            // The tile stays beside the words at every size, as in my own trades.
            HStack(alignment: isLarge ? .top : .center, spacing: 12) {
                if let market = item.symbol, !market.isEmpty { MarketTile(market: market) }
                layout {
                    trade.frame(maxWidth: .infinity, alignment: .leading)
                    if let result { Text(result).font(.pitButton(20)).tracking(-0.3).monospacedDigit() }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            if hasWordsUnderIt { Hair() }
        }
    }

    private var trade: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(item.what ?? "A trade").font(.pitButton(18))
            if let plan {
                Text(plan).font(.pitLabel(15)).foregroundStyle(item.inPlan == false ? Color.mark : Color.soft)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Nil when the trader didn't say, so nobody is told a guess.
    private var plan: String? {
        switch item.inPlan {
        case true?: "In the plan"
        case false?: item.fault.map { "Not in the plan, \($0)" } ?? "Not in the plan"
        case nil: nil
        }
    }

    private var result: String? {
        guard let dollars = item.result else { return nil }
        if dollars == 0 { return "Even" }
        return (dollars < 0 ? "−" : "+") + abs(dollars).dollars
    }
}

/// Who, what kind of thing it is, and when.
struct Byline: View {
    let name: String
    var photo: String?
    var note: String?
    let at: Date
    var size: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // At the largest text sizes the time gets its own line, so the note isn't cut off.
        let isLarge = type.isAccessibilitySize
        HStack(spacing: 10) {
            Photo(name: name, address: photo, size: size)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.pitButton(17)).lineLimit(1)
                if let note { Text(note).font(.pitLabel(14)).foregroundStyle(Color.soft).lineLimit(1) }
                if isLarge { time }
            }
            Spacer(minLength: 8)
            if !isLarge { time.frame(maxHeight: note == nil ? nil : .infinity, alignment: .top) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: size).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(at.onTheFloor).font(.pitLabel(14)).foregroundStyle(Color.soft)
    }
}

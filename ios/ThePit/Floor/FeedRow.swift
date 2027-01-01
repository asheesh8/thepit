import SwiftUI

/// One post, as a square block. Every one has the same parts in the same order: who and when, the picture, what the
/// trade was, the words, then replies and props.
struct FloorRow: View {
    let item: FloorItem
    /// In the feed a tap opens it. On its own page it is already open.
    var opens = true
    /// Just to look at, before it is shared.
    var still = false
    /// On its own page, where the replies are counted under it.
    var callOut: (() -> Void)?
    @Environment(Pit.self) private var pit
    @State private var place = CGPoint.zero

    private var key: AnyHashable { AnyHashable(item.ref) }

    var body: some View {
        Block(marked: item.inPlan == false) {
            Button { pit.floor.open(.person(item.by)) } label: { Byline(name: item.name, photo: item.photo, note: kind, at: item.at, marks: item.marks).padding(.horizontal, 14).padding(.vertical, 11) }
                .buttonStyle(Pressed()).disabled(still)
            if opens {
                Button(action: open) { middle }.buttonStyle(Pressed()).accessibilityLabel(spoken).accessibilityHint("Opens it")
            } else {
                middle.accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(.isStaticText)
            }
            if !still { Hair(); ending }
        }
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { place = $0 }
        .opacity(opens && pit.floor.isLifted(key) ? 0 : 1)
    }

    private func open() { pit.floor.open(.item(item.ref), lifting: key, from: place) }

    private var kind: String { item.kind == .post ? "Wrote a post" : item.practice == true ? "Shared a backtest" : "Shared a trade" }
    /// Only in the feed. Its own page has all of it.
    private var short: String? { opens ? item.beginning : nil }
    private var words: String { short ?? item.body }

    /// Read out as the sentence its trader would say.
    private var spoken: String {
        let said = item.kind == .trade ? item.sentence.map(\.text).joined(separator: " ") : ""
        return [said, words, item.next.map { $0.isEmpty ? "" : "Next time: \($0)" } ?? "", item.chart == nil ? "" : "With a picture.", short == nil ? "" : "Read it all"].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var middle: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let chart = item.chart { Chart(url: chart, name: item.name, tallest: opens ? 440 : nil) }
            if item.kind == .trade { Facts(item: item) }
            if !words.isEmpty || item.more != nil || item.next?.isEmpty == false {
                VStack(alignment: .leading, spacing: 8) {
                    if let more = item.more { Text(more).font(.pitLabel(15)).foregroundStyle(Color.soft) }
                    if !words.isEmpty {
                        Text(words).font(.custom(PitFont.regular, size: item.kind == .post && item.body.count <= 90 ? 22 : 18, relativeTo: .body)).tracking(-0.1)
                    }
                    if let next = item.next, !next.isEmpty { (Text("Next time: ").font(.pitButton(17)) + Text(next).font(.custom(PitFont.regular, size: 17, relativeTo: .body))) }
                    if short != nil { Text("Read it all").font(.pitButton(16)) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.top, item.kind == .post && item.chart == nil ? 0 : 12).padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var ending: some View {
        HStack(spacing: 0) {
            if opens {
                FootButton(label: repliesLabel, action: open)
                footDivider
            } else if let callOut {
                FootButton(label: "Call it out", action: callOut)
                footDivider
            }
            FillButton(
                label: item.props == 0 ? "Props" : "Props \(item.props)",
                on: item.mine, paper: .card, size: 16, height: 54, wide: true, edge: false
            ) { pit.floor.props(item.ref) }
        }
        .padding(.trailing, 1).padding(.bottom, 1)
    }

    private var footDivider: some View {
        Color.line.frame(width: 1, height: 46).accessibilityHidden(true)
    }

    private var repliesLabel: String {
        switch item.replies {
        case 0: "Reply"
        case 1: "1 reply"
        default: "\(item.replies) replies"
        }
    }
}

/// A plain button in the foot of a post, beside Props.
private struct FootButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.pitButton(16)).lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

/// What the trade was, always in the same three places.
private struct Facts: View {
    let item: FloorItem
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.pitScale) private var scale

    var body: some View {
        let result = item.result.map { $0 == 0 ? "Even" : ($0 < 0 ? "−" : "+") + abs($0).dollars } ?? "Not said"
        VStack(spacing: 0) {
            Hair()
            if type.isAccessibilitySize {
                VStack(spacing: 0) { cell("Result", result); Hair(); cell("Trade", item.what ?? "Not said"); Hair(); plan }
            } else {
                HStack(spacing: 0) {
                    cell("Result", result).frame(width: scale < 0.9 ? 92 : 104)
                    between
                    cell("Trade", item.what ?? "Not said").frame(width: scale < 0.9 ? 116 : 126)
                    between
                    plan
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if !item.body.isEmpty || item.more != nil || item.next?.isEmpty == false { Hair() }
        }
    }

    private var between: some View { Color.line.frame(width: 1) }
    private var plan: some View {
        cell("In the plan?", item.inPlan.map { $0 ? "Yes" : item.fault.map { "No, \($0)" } ?? "No" } ?? "Not said").foregroundStyle(item.inPlan == false ? Color.mark : Color.ink)
    }

    private func cell(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.pitLabel(13)).foregroundStyle(Color.soft)
            Text(value).font(.pitButton(scale < 0.9 ? 18 : 20)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Who, what kind of thing it is, and when.
struct Byline: View {
    let name: String
    var photo: String?
    var note: String?
    let at: Date
    var size: CGFloat = 40
    var marks: String?
    var body: some View {
        HStack(spacing: 10) {
            Photo(name: name, address: photo, size: size)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.pitButton(17)).lineLimit(1)
                if let note { Text(note).font(.pitLabel(14)).foregroundStyle(Color.soft).lineLimit(1) }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 7) {
                Text(at.onTheFloor).font(.pitLabel(14)).foregroundStyle(Color.soft)
                if let marks { PlanMarks(marks: marks) }
            }
            .frame(maxHeight: note == nil ? nil : .infinity, alignment: .top)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: size).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One small mark for each of someone's newest shared trades, the newest at the right: tall is in the plan, short and
/// red is not. Only what they shared, and only as many as there are.
struct PlanMarks: View {
    let marks: String
    var tall: CGFloat = 12

    var body: some View {
        // One or two would look like a stray dot, or like something new.
        if marks.count >= 3 {
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    (mark == "1" ? Color.ink : .mark).frame(width: 4.5, height: mark == "1" ? tall : 6)
                }
            }
            .frame(height: tall, alignment: .bottom)
            .accessibilityElement()
            .accessibilityLabel(spoken)
        }
    }

    private var spoken: String {
        "In the plan on \(marks.filter { $0 == "1" }.count) of their last \(marks.count) shared trades"
    }
}

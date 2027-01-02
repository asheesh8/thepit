import SwiftUI

extension String {
    /// The same words without their period, to carry on in a sentence.
    var unended: String { hasSuffix(".") ? String(dropLast()) : self }
    /// Numbers stay on the line with what they count: "4 trades", "1 of 20".
    var glued: String {
        replacing(#/(\d) (?=[a-z])/#) { "\($0.1)\u{A0}" }.replacing(#/(\d\x{A0}of) (?=\d)/#) { "\($0.1)\u{A0}" }
    }
    /// Words a trader typed, closed with a period if they left it off.
    var ended: String { last.map { ".!?".contains($0) } ?? true ? self : self + "." }
}

extension Phrase {
    static func plan(_ kept: Bool, starts: Bool = false) -> Phrase {
        var phrase = mine(kept ? "in my plan." : "not in my plan.")
        if starts { phrase.text = phrase.text.prefix(1).uppercased() + phrase.text.dropFirst() }
        phrase.warns = !kept
        return phrase
    }
    /// Bold words that aren't a check-in answer, so they can't be tapped to change one.
    static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) }
}

/// Body copy in the app's two weights: thin words are the app's, bold words are the trader's.
/// Lines sit closer than the font's own line box, which is too open for sizes above 20.
struct Words: View {
    let phrases: [Phrase]
    private let base: CGFloat
    @ScaledMetric private var scaled: CGFloat
    /// Big words are already big, so they grow less than small ones at the largest text settings.
    private var size: CGFloat { min(scaled, base * (base >= 42 ? 1.15 : base >= 30 ? 1.35 : 2)) }

    init(_ phrases: [Phrase], size: CGFloat) {
        self.phrases = phrases
        base = size
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    private struct Word: Identifiable {
        let id: Int
        let text: String
        let bold, warns: Bool
    }
    private var words: [Word] {
        phrases.flatMap { phrase in
            (base > 44 ? phrase.text : phrase.text.glued).split(separator: " ").map {
                (String($0), phrase.answers != nil, phrase.warns)
            }
        }
        .enumerated().map { Word(id: $0.offset, text: $0.element.0, bold: $0.element.1, warns: $0.element.2) }
    }

    var body: some View {
        Lines(space: size * 0.2, line: size * 1.08) {
            ForEach(words) { word in
                Text(verbatim: word.text)
                    .font(.custom(word.bold ? PitFont.bold : PitFont.regular, fixedSize: size))
                    .tracking(size * (size > 24 ? -0.025 : -0.01))
                    .foregroundStyle(word.warns ? AnyShapeStyle(Color.mark) : AnyShapeStyle(.foreground))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phrases.map(\.text).joined(separator: " "))
        .accessibilityAddTraits(.isStaticText)
    }
}

private struct Lines: Layout {
    let space: CGFloat
    let line: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let places = arrange(subviews, width: width)
        return CGSize(
            width: width.isFinite ? width : places.map { $0.x + $0.width }.max() ?? 0,
            height: (places.last?.y ?? 0) + line
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(
                at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y + line / 2),
                anchor: .leading,
                proposal: ProposedViewSize(width: place.width, height: nil)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [(x: CGFloat, y: CGFloat, width: CGFloat)] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        return subviews.map { view in
            let wide = min(view.sizeThatFits(.unspecified).width, width)
            if x > 0, x + wide > width {
                x = 0
                y += line
            }
            defer { x += wide + space }
            return (x, y, wide)
        }
    }
}

/// One number, as large as `largest` or as the page is wide. Its height follows its size, so a long
/// number leaves no hole around it.
struct Huge: View {
    let text: String
    var largest: CGFloat = 176
    @Environment(\.pitWidth) private var width

    var body: some View {
        let widest = String(text.map { $0.isNumber ? "0" : $0 })
        let size = min(largest, width / max(SentenceLayout.measure(widest, bold: true), 0.1))
        (Text(verbatim: String(text.dropLast())).tracking(-0.045 * size) + Text(verbatim: String(text.suffix(1))))
            .font(.pitBold(size))
            .monospacedDigit()
            .fixedSize()
            // The digits are about 0.7 of the size; the font's own box leaves a hole above and below.
            .frame(height: size * 0.86)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

extension View {
    /// Tells a page's parts how big the iPhone is.
    func fitted(to screen: CGSize) -> some View {
        environment(\.pitScale, min(1, max(0.7, screen.height / 780))).environment(\.pitWidth, screen.width - 48)
    }
}

struct Rule: View {
    /// On the panel, not on the page.
    var faint = false
    var body: some View { (faint ? Color.panelLine : .line).frame(height: 1.5).accessibilityHidden(true) }
}

/// A large tappable line on the panel.
struct Shout: View {
    let label: String
    var size: CGFloat = 56
    let action: () -> Void
    var body: some View { Answer(label: label, size: size, height: size * 1.4, action: action) }
}

struct Keypad: View {
    @Binding var digits: String
    var minus = false
    @Environment(\.pitScale) private var scale

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
            ForEach(1..<10) { number in key("\(number)") { add(number) } }
            if minus {
                key("±", says: "Below zero or above") {
                    digits = digits.hasPrefix("-") ? String(digits.dropFirst()) : "-" + digits
                }
            } else {
                Color.clear.frame(height: 1)
            }
            key("0") { add(0) }
            Button {
                if !digits.isEmpty { digits.removeLast() }
            } label: {
                Image(systemName: "delete.left").font(.system(size: 30, weight: .bold)).frame(
                    maxWidth: .infinity,
                    minHeight: height
                ).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel("Delete")
        }
    }

    private var height: CGFloat { max(46, 62 * scale) }

    private func add(_ number: Int) {
        let plain = digits.replacingOccurrences(of: "-", with: "")
        if plain == "0" { digits = digits.replacingOccurrences(of: "0", with: "") }
        if plain.count < 7 { digits += "\(number)" }
    }

    private func key(_ label: String, says: String? = nil, _ action: @escaping () -> Void) -> some View {
        Key(action: action) {
            Text(label).font(.pitBold(44 * max(scale, 0.8))).frame(maxWidth: .infinity, minHeight: height).contentShape(
                Rectangle()
            )
        }
        .accessibilityLabel(says ?? label)
    }
}

/// A key counts the moment the finger touches it, like the keys of a phone. A button waits for the finger to lift,
/// and when the phone is busy it can light up and still not count.
private struct Key<Label: View>: View {
    let action: () -> Void
    @ViewBuilder var label: Label
    @State private var counted = false

    var body: some View {
        // VoiceOver presses without touching, so the button still has its own action.
        Button {
            if counted { counted = false } else { action() }
        } label: {
            label
        }
        .buttonStyle(
            Touch { down in
                if down {
                    counted = true
                    action()
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { counted = false }
                }
            }
        )
    }

    private struct Touch: ButtonStyle {
        let changed: (Bool) -> Void
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.55 : 1).onChange(of: configuration.isPressed) {
                _,
                down in changed(down)
            }
        }
    }
}

/// A question: the sentence so far on the page, the answers on the panel.
struct Asking<Answers: View>: View {
    let left: String
    var back: (() -> Void)?
    var cancel: (() -> Void)?
    let phrases: [Phrase]
    var largest: CGFloat = 72
    @ViewBuilder var answers: Answers

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                HStack {
                    if let back { Button("Back", action: back).buttonStyle(Reach(.leading)) } else { Text(left) }
                    Spacer()
                    if let cancel { Button("Cancel", action: cancel).buttonStyle(Reach(.trailing)) }
                }
                .font(.pitLabel(15))
                .foregroundStyle(Color.soft)
                .frame(minHeight: 44)
                .padding(.horizontal, 24)
                .modifier(Arrives(part: .bar))
                SentenceView(phrases: phrases, largest: largest, ink: .ink, moves: true)
                    .padding(.leading, 24)
                    .padding(.trailing, 20)
                    .padding(.bottom, 14)
                answers.fitted(to: screen.size)
            }
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }
}

/// A line of typing on the panel.
struct Line: View {
    let label: String
    @Binding var text: String
    var limit = 90
    var done: () -> Void = {}
    @FocusState private var focused: Bool
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        VStack(spacing: 0) {
            TextField("", text: $text, prompt: Text(label).foregroundStyle(Color.panelInk.opacity(0.72)))
                .font(.pitBold(30))
                .tint(Color.panelMark)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(done)
                .onChange(of: text) { _, new in if new.count > limit { text = String(new.prefix(limit)) } }
                .frame(minHeight: 56)
                .accessibilityLabel(label)
            Rectangle().frame(height: 2)
        }
        // The first keyboard takes a moment to load and holds everything up, so the page shows first.
        .task {
            try? await Task.sleep(for: .seconds(motion?.moving == true ? 0.4 * Motion.pace : 0.05))
            focused = true
        }
    }
}

/// Read it back, then hold.
struct HoldPage: View {
    let left: String
    let phrases: [Phrase]
    let label: String
    var back: (() -> Void)?
    let cancel: () -> Void
    let done: () -> Void
    @State private var letGo = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: left) {
                HStack(spacing: 20) {
                    if let back { Button("Back", action: back).buttonStyle(Reach(.leading)) }
                    Button("Cancel", action: cancel).buttonStyle(Reach(.trailing))
                }
            }
            SentenceView(phrases: phrases, largest: 50, ink: .ink, moves: true)
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 14)
            if letGo {
                Button("Can’t hold? Tap here instead", action: done).font(.pitLabel(17)).frame(
                    maxWidth: .infinity,
                    minHeight: 48
                )
            }
            HoldPanel(label: label, slipped: { letGo = true }, done: done)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }
}

/// The panel to hold. A red line is drawn across its top while the finger is down, and nothing else moves.
struct HoldPanel: View {
    let label: String
    var says: String?
    var identifier = "hold"
    var slipped: () -> Void = {}
    let done: () -> Void
    @State private var holding = false
    private let seconds = 1.2 * Motion.pace

    var body: some View {
        Text(holding ? "Keep holding" : label)
            .font(.pitBold(30)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.7)
            .modifier(Arrives())
            .frame(maxWidth: .infinity, minHeight: 76)
            .foregroundStyle(Color.panelInk)
            .overlay(alignment: .top) {
                SignedLine(drawn: holding ? 1 : 0).animation(
                    holding ? .linear(duration: seconds) : .easeOut(duration: 0.2),
                    value: holding
                )
            }
            .modifier(PanelBack())
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: seconds, maximumDistance: 60, perform: done) { now in
                if holding, !now { slipped() }
                holding = now
            }
            .sensoryFeedback(.impact, trigger: holding) { _, now in now }
            .accessibilityElement()
            .accessibilityLabel(says ?? label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, done)
            .accessibilityIdentifier(identifier)
    }
}

struct SignedLine: View {
    let drawn: CGFloat
    var body: some View {
        Color.panelLine.overlay { Color.mark.scaleEffect(x: drawn, anchor: .leading) }.frame(height: 6)
            .accessibilityHidden(true)
    }
}

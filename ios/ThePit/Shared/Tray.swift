import SwiftUI

/// The panel that holds the answers.
struct Tray<Content: View>: View {
    var question: String?
    @ViewBuilder var content: Content
    @Environment(\.pitScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let question {
                Text(question).font(.pitLabel(16)).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8).modifier(Arrives(part: .question)).id(question).accessibilityAddTraits(
                        .isHeader
                    )
            }
            // Keypads, switches and lines wait until the old answers have gone.
            content.modifier(Arrives(part: .tray))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        // iPhones with a Home button have no space of their own at the bottom.
        .padding(.bottom, scale < 0.9 ? 12 : 4)
        .foregroundStyle(Color.panelInk)
        .modifier(PanelBack())
    }
}

/// Answers and numbers shrink a little on short iPhones, but never below a 44 point target.
private struct ScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private struct WidthKey: EnvironmentKey { static let defaultValue: CGFloat = 327 }
extension EnvironmentValues {
    /// Width inside the page margins.
    var pitWidth: CGFloat {
        get { self[WidthKey.self] }
        set { self[WidthKey.self] = newValue }
    }
    var pitScale: CGFloat {
        get { self[ScaleKey.self] }
        set { self[ScaleKey.self] = newValue }
    }
}

struct Answer: View {
    let label: String
    let size: CGFloat
    let height: CGFloat
    /// Puts this market's tile in front. Only the words lift off into the sentence, never the tile.
    var market: String?
    let action: () -> Void
    @Environment(\.pitScale) private var scale
    @Environment(Motion.self) private var motion: Motion?
    @State private var id = UUID()

    var body: some View {
        Button {
            motion?.lift(id)
            action()
        } label: {
            HStack(spacing: 10) {
                if let market { MarketTile(market: market, size: 32).modifier(Arrives()) }
                words
            }
            .frame(maxWidth: .infinity, minHeight: max(44, height * scale), alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }

    private var words: some View {
        Text(label)
            .font(.pitBold(size * max(scale, 0.8)))
            .tracking(-0.025 * size)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .modifier(Arrives())
            .modifier(Lifts(id: id, text: label))
    }
}

struct Main: View {
    let label: String
    /// Its words go into the sentence. "That’s it" doesn't.
    var carries = true
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(Motion.self) private var motion: Motion?
    @State private var id = UUID()

    var body: some View {
        Button {
            if carries { motion?.lift(id) }
            action()
        } label: {
            Text(label)
                .font(.pitButton(21))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .modifier(Lifts(id: id, text: label, bare: false))
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 58)
                .foregroundStyle(enabled ? Color.buttonInk : .panelInk)
                .background(enabled ? Color.button : .clear)
                .overlay { if !enabled { Rectangle().strokeBorder(Color.panelInk, lineWidth: 2) } }
                .modifier(Arrives())
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

struct Plain: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).font(.pitButton(20)).lineLimit(1).minimumScaleFactor(0.7).modifier(Arrives()).frame(
                minHeight: 50
            ).contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}

/// A word that can be tapped anywhere in a finger's width around it, not just on its letters.
struct Reach: ButtonStyle {
    let edge: Alignment
    init(_ edge: Alignment = .leading) { self.edge = edge }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minWidth: 44, minHeight: 44, alignment: edge).contentShape(Rectangle()).opacity(
            configuration.isPressed ? 0.55 : 1
        )
    }
}

/// A big number with minus and plus. Hold to go faster, or tap the number to type it.
struct Counter: View {
    let value: Int
    let shown: String
    let caption: String
    let step: Int
    let range: ClosedRange<Int>
    let type: () -> Void
    let set: (Int) -> Void
    @Environment(\.pitScale) private var scale
    @Environment(\.pitWidth) private var width

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: type) {
                BigNumber(text: shown, size: 78 * max(scale, 0.75), width: width / 2 - 14).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("Type \(caption), now \(shown)")
            .accessibilityIdentifier("type \(caption)")
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(caption).font(.pitLabel(16)).lineLimit(1).minimumScaleFactor(0.7)
                // Keeps the line as tall when the caption shrinks, so both pairs of buttons stay level.
                Text(verbatim: "\u{200B}").font(.pitLabel(16)).accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                button("minus", by: -step, "Lower")
                button("plus", by: step, "Raise")
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func button(_ symbol: String, by change: Int, _ verb: String) -> some View {
        Button {
            set(min(max(value + change, range.lowerBound), range.upperBound))
        } label: {
            Image(systemName: symbol).font(.system(size: 25, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: max(50, 60 * scale))
                .overlay { Rectangle().strokeBorder(Color.panelInk, lineWidth: 2) }
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("\(verb) \(caption), now \(shown)")
        .accessibilityIdentifier("\(symbol) \(caption)")
    }
}

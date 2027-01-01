import SwiftUI

/// The red panel that holds the answers.
struct Tray<Content: View>: View {
    var question: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let question {
                Text(question).font(.pitLabel(16)).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 4)
        .foregroundStyle(.white)
        .background(Color.pit.ignoresSafeArea(edges: .bottom))
    }
}

/// Answers and numbers shrink a little on short iPhones, but never below a 44 point target.
private struct ScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues {
    var pitScale: CGFloat {
        get { self[ScaleKey.self] }
        set { self[ScaleKey.self] = newValue }
    }
}

struct Answer: View {
    let label: String
    let size: CGFloat
    let height: CGFloat
    let action: () -> Void
    @Environment(\.pitScale) private var scale

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.pitBold(size * max(scale, 0.8)))
                .tracking(-0.025 * size)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: max(44, height * scale), alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

struct Main: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.pitBold(21))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: 58)
                .foregroundStyle(Color.pit)
                .background(.white)
        }
        .buttonStyle(Pressed())
    }
}

struct Plain: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).font(.pitBold(20)).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 50).contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}

/// A big number with minus and plus. Hold to go faster.
struct Counter: View {
    let value: Int
    let shown: String
    let caption: String
    let step: Int
    let range: ClosedRange<Int>
    let set: (Int) -> Void
    @Environment(\.pitScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(shown)
                .font(.pitBold(78 * max(scale, 0.75)))
                .tracking(-0.05 * 78)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(height: 74 * max(scale, 0.75))
            Text(caption).font(.pitLabel(16)).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 30) {
                button("minus", by: -step, "Lower")
                button("plus", by: step, "Raise")
            }
            .padding(.leading, -10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func button(_ symbol: String, by change: Int, _ verb: String) -> some View {
        Button { set(min(max(value + change, range.lowerBound), range.upperBound)) } label: {
            Image(systemName: symbol).font(.system(size: 25, weight: .bold)).frame(width: 48, height: 54).contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("\(verb) \(caption), now \(shown)")
        .accessibilityIdentifier("\(symbol) \(caption)")
    }
}

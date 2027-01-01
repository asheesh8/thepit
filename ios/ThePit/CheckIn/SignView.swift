import SwiftUI

/// Read it back, then hold. Red fills the page from the bottom while the finger is down.
struct SignView: View {
    let checkIn: CheckIn
    let change: (CheckIn.Step) -> Void
    let sign: () -> Void
    @State private var holding = false
    @Environment(\.accessibilityReduceMotion) private var still
    private let seconds = 1.2 * Motion.pace

    var body: some View {
        ZStack {
            page(ink: .pit, paper: .white, label: "Hold to sign", moves: true)
            page(ink: .white, paper: .pit, label: "Keep holding")
                .mask { Fill(amount: still || holding ? 1 : 0).ignoresSafeArea() }
                .opacity(still && !holding ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .animation(holding ? .linear(duration: seconds) : .easeOut(duration: 0.2), value: holding)
        .sensoryFeedback(.impact, trigger: holding) { _, now in now }
    }

    private func page(ink: Color, paper: Color, label: String, moves: Bool = false) -> some View {
        VStack(spacing: 0) {
            TopBar(left: checkIn.day.name) {
                Menu("Change something") {
                    ForEach(checkIn.steps, id: \.self) { step in Button(step.name) { change(step) } }
                }
                .frame(minHeight: 44)
            }
            SentenceView(phrases: checkIn.sentence(paragraphs: true), largest: 42, ink: ink, moves: moves, change: change)
                .modifier(WhyAbove(phrases: checkIn.sentence(paragraphs: true), largest: 42))
                .padding(.leading, 24)
                .padding(.trailing, 20)
                .padding(.top, 6)
                .padding(.bottom, 8)
            // For anyone who can't hold.
            Button("Can’t hold? Tap here to sign", action: sign)
                .font(.pitLabel(17))
                .frame(maxWidth: .infinity, minHeight: 48)
            Text(label)
                .font(.pitBold(30))
                .tracking(-0.7)
                .modifier(Arrives())
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                .foregroundStyle(.white)
                .modifier(PanelBack(moves: moves))
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: seconds, maximumDistance: 60, perform: sign) { now in
                    holding = now
                }
                .accessibilityElement()
                .accessibilityLabel("Sign")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, sign)
                .accessibilityIdentifier("sign")
        }
        .foregroundStyle(ink)
        .tint(ink)
        .background { if moves { Paper() } else { paper.ignoresSafeArea() } }
    }
}

private struct Fill: Shape {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.maxY - rect.height * amount, width: rect.width, height: rect.height * amount))
    }
}

struct SignedView: View {
    let checkIn: CheckIn
    let done: () -> Void

    private var signed: String {
        "Signed \(checkIn.day.name), \((checkIn.signedAt ?? .now).formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: signed) { EmptyView() }
            SentenceView(phrases: checkIn.sentence(paragraphs: true), largest: 42, ink: .white)
                .modifier(WhyAbove(phrases: checkIn.sentence(paragraphs: true), largest: 42))
                .padding(.leading, 24)
                .padding(.trailing, 20)
                .padding(.top, 6)
                .padding(.bottom, 8)
            // The same height as the page they signed, so the words stay where they were.
            Main(label: checkIn.notTrading ? "Done" : "Start the day", action: done)
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
                .frame(height: 48 + 76, alignment: .bottom)
        }
        .foregroundStyle(.white)
        .background { Paper(red: true) }
        .sensoryFeedback(.success, trigger: checkIn.signedAt, condition: { _, _ in true })
    }
}

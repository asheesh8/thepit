import SwiftUI

/// Read it back, then hold.
struct SignView: View {
    let checkIn: CheckIn
    let change: (CheckIn.Step) -> Void
    let sign: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: checkIn.day.name) {
                Menu("Change something") {
                    ForEach(checkIn.steps, id: \.self) { step in Button(step.name) { change(step) } }
                }
                .frame(minHeight: 44)
            }
            SentenceView(
                phrases: checkIn.sentence(paragraphs: true),
                largest: 42,
                ink: .ink,
                moves: true,
                change: change
            )
            .modifier(WhyBeforeSigning(sentence: checkIn.sentence(paragraphs: true), largestSize: 42))
            .padding(.leading, 24)
            .padding(.trailing, 20)
            .padding(.top, 6)
            .padding(.bottom, 8)
            // For anyone who can't hold.
            Button("Can’t hold? Tap here to sign", action: sign)
                .font(.pitLabel(17))
                .frame(maxWidth: .infinity, minHeight: 48)
            HoldPanel(label: "Hold to sign", says: "Sign", identifier: "sign", done: sign)
        }
        .foregroundStyle(Color.ink)
        .tint(Color.soft)
        .background { Paper() }
    }
}

/// The same page with the line drawn all the way across. Nothing moves, so the words stay where they were signed.
struct SignedView: View {
    let checkIn: CheckIn
    let done: () -> Void

    private var signed: String {
        "Signed \(checkIn.day.name), \((checkIn.signedAt ?? .now).formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: signed) { EmptyView() }
            SentenceView(phrases: checkIn.sentence(paragraphs: true), largest: 42, ink: .ink)
                .modifier(WhyBeforeSigning(sentence: checkIn.sentence(paragraphs: true), largestSize: 42))
                .padding(.leading, 24)
                .padding(.trailing, 20)
                .padding(.top, 6)
                .padding(.bottom, 8 + 48)
            Main(label: checkIn.notTrading ? "Done" : "Start the day", action: done)
                .padding(.horizontal, 24)
                .padding(.top, 15)
                .padding(.bottom, 3)
                .overlay(alignment: .top) { SignedLine(drawn: 1) }
                .modifier(PanelBack())
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
        .sensoryFeedback(.success, trigger: checkIn.signedAt, condition: { _, _ in true })
    }
}

import SwiftUI

/// One small line with their why, over the sentence they are about to sign.
/// The sentence matters more, so the line stays away when there isn't room for both.
struct WhyBeforeSigning: ViewModifier {
    /// The sentence under it, and how large it may be, to work out whether both fit.
    let sentence: [Phrase]
    let largestSize: CGFloat
    @Environment(Pit.self) private var pit
    @ScaledMetric(relativeTo: .subheadline) private var lineHeight: CGFloat = 50

    func body(content: Content) -> some View {
        if let why = pit.store.why {
            GeometryReader { area in
                VStack(alignment: .leading, spacing: 0) {
                    if fits(in: area.size) { line(why) }
                    content
                }
            }
        } else {
            content
        }
    }

    private func line(_ why: String) -> some View {
        (Text("I do this ").font(.pitLabel(17)) + Text(why.ended).font(.pitButton(17)))
            .lineLimit(2).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: lineHeight, maxHeight: lineHeight, alignment: .topLeading)
            .accessibilityIdentifier("why")
            .modifier(Arrives(part: .page))
    }

    private func fits(in area: CGSize) -> Bool {
        let room = CGSize(width: area.width, height: area.height - lineHeight)
        guard room.height > 0 else { return false }
        return SentenceLayout(sentence, in: room, largest: largestSize).height <= room.height
    }
}

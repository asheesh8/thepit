import SwiftUI

extension Bundle {
    /// The app's public name. It lives only in the project's display name setting, so it can change in one place.
    var appName: String { object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "the app" }
}

enum PitFont {
    static let regular = "FamiljenGrotesk-Regular"
    static let medium = "FamiljenGrotesk-Medium"
    static let bold = "FamiljenGrotesk-Bold"
}

extension Font {
    /// Small labels grow with the reader's text size setting.
    static func pitLabel(_ size: CGFloat) -> Font { .custom(PitFont.medium, size: size, relativeTo: .subheadline) }
    /// Button labels, which grow with the text size setting.
    static func pitButton(_ size: CGFloat) -> Font { .custom(PitFont.bold, size: size, relativeTo: .body) }
    static func pitBold(_ size: CGFloat) -> Font { .custom(PitFont.bold, fixedSize: size) }
}

extension Color {
    static let pit = Color(red: 201 / 255, green: 42 / 255, blue: 55 / 255)
}

/// Figures as large as `size` or as the width allows. The last digit is spaced normally, because tight
/// spacing after it would cut its edge off.
struct BigNumber: View {
    let text: String
    let size: CGFloat
    let width: CGFloat

    var body: some View {
        let fits = min(size, width / max(SentenceLayout.measure(text, bold: true), 0.1))
        (Text(text.dropLast()).tracking(-0.045 * fits) + Text(text.suffix(1)))
            .font(.pitBold(fits))
            .fixedSize()
            .frame(height: size * 0.92, alignment: .leading)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

/// A bold statement in the sentence's own tight lines.
struct Statement: View {
    let text: String
    let size: CGFloat
    let width: CGFloat

    var body: some View {
        let layout = SentenceLayout([.answer(text, .argument)], in: CGSize(width: width, height: size * 5), largest: size)
        SentenceView(phrases: [.answer(text, .argument)], largest: size, ink: .white, steady: false)
            .frame(width: width, height: layout.height)
    }
}

struct TopBar<Trailing: View>: View {
    let left: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text(left)
            Spacer()
            trailing
        }
        .font(.pitLabel(15))
        .frame(minHeight: 44)
        .padding(.horizontal, 24)
        .modifier(Arrives(part: .bar))
    }
}

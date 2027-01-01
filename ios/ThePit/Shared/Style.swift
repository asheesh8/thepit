import SwiftUI

enum PitFont {
    static let regular = "FamiljenGrotesk-Regular"
    static let medium = "FamiljenGrotesk-Medium"
    static let bold = "FamiljenGrotesk-Bold"
}

extension Font {
    /// Small labels grow with the reader's text size setting.
    static func pitLabel(_ size: CGFloat) -> Font { .custom(PitFont.medium, size: size, relativeTo: .subheadline) }
    static func pitBold(_ size: CGFloat) -> Font { .custom(PitFont.bold, fixedSize: size) }
}

extension Color {
    static let pit = Color(red: 201 / 255, green: 42 / 255, blue: 55 / 255)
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
    }
}

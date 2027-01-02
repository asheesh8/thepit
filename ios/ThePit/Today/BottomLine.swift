import SwiftUI

/// The one line above the panel on Today, which opens something.
struct BottomLine: View {
    var symbol: Symbol?
    var name: String?
    let words: String
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                // At the largest text sizes the words need its room.
                if let symbol, !textSize.isAccessibilitySize { SymbolPicture(symbol: symbol, size: 20, grows: true) }
                let layout =
                    textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    if let name {
                        Text(name)
                            .font(.custom(PitFont.regular, size: 19, relativeTo: .body))
                            .foregroundStyle(Color.soft)
                    }
                    Text(words)
                        .font(.pitButton(19))
                        .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

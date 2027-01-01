import SwiftUI

/// A box to type in, with what goes there written above it. The edge turns dark while it is being typed in.
struct Field<Input: View>: View {
    let label: String
    let active: Bool
    /// Something short about what was typed, such as how the name will look.
    var note = ""
    /// Called when the box is tapped anywhere, not just on its words.
    let focus: () -> Void
    @ViewBuilder var input: Input

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.pitLabel(13)).foregroundStyle(Color.soft).accessibilityHidden(true)
            input
                .font(.custom(PitFont.regular, size: 20, relativeTo: .body)).tint(Color.mark)
                .frame(minHeight: 26)
                .accessibilityLabel(label)
            if !note.isEmpty { Text(note).font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(active ? Color.ink : .line, lineWidth: 1.5).allowsHitTesting(false).accessibilityHidden(true) }
        .contentShape(Rectangle())
        .onTapGesture(perform: focus)
    }
}

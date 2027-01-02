import SwiftUI

/// The square at the top right of every tab. It opens my page: with my photo or first letter once I'm signed in,
/// and with the outline of a person before that.
struct MyPageCorner: View {
    private let side: CGFloat = 36
    @Environment(Pit.self) private var pit

    var body: some View {
        Button {
            pit.openMyPage()
        } label: {
            picture
                .frame(width: side, height: side)
                .frame(width: 44, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel("My page")
    }

    @ViewBuilder private var picture: some View {
        if let me = pit.floor.me {
            Photo(name: me.name, address: me.photo, size: side)
        } else {
            Image(systemName: "person")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: side, height: side)
                .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
        }
    }
}

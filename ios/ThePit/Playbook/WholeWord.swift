import SwiftUI

/// A word that can be tapped anywhere in a finger's width around it, not just on its letters.
/// The social side has the same thing as Reach. One of them goes when the branches join.
struct WholeWord: ButtonStyle {
    let edge: Alignment
    init(_ edge: Alignment = .leading) { self.edge = edge }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minWidth: 44, minHeight: 44, alignment: edge).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.55 : 1)
    }
}

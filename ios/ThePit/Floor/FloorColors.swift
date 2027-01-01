import SwiftUI

/// What each color on the Floor is for. A new look changes these lines and nothing else here.
extension Color {
    /// The page, and the words on it.
    static let paper = Color.white, ink = Color.pit
    /// The panel at the bottom, and the words on it.
    static let panel = Color.pit, panelInk = Color.white
    /// A trade that wasn't in the plan.
    static let broke = Color.pit, brokeInk = Color.white
    /// My own words in a chat.
    static let said = Color.pit, saidInk = Color.white
    /// The dark parts of someone's photo.
    static let shade = Color.pit
}

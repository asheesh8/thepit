import SwiftUI

/// Every color in the app, named for what it is for. Pages use these names and never a color itself,
/// so the whole app changes here. For now they hold the red and white the app already has.
extension Color {
    /// The page, and the words on it.
    static let paper = Color.white
    static let ink = Color.pit
    /// Dates, hints and anything that can wait.
    static let soft = Color.pit
    /// Lines between things on the page.
    static let line = Color.pit

    /// The panel at the bottom, and the words on it.
    static let panel = Color.pit
    static let panelInk = Color.white
    static let panelLine = Color.white.opacity(0.45)
    /// The line under the tab that is open, and the cursor.
    static let panelMark = Color.white

    /// The main button on the panel, and its label.
    static let button = Color.white
    static let buttonInk = Color.pit
    /// A small button on the page that is switched on, such as props.
    static let on = Color.pit
    static let onInk = Color.white

    /// My own chat messages.
    static let said = Color.pit
    static let saidInk = Color.white

    /// The one color that means something: the blank being filled in, a limit, signing.
    static let mark = Color.pit
    /// A trade outside the plan, or a day a limit was broken: behind it, its words, and the words that say so.
    static let broke = Color.pit
    static let brokeInk = Color.white
    static let brokeMark = Color.white
}

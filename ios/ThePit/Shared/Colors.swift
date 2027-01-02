import SwiftUI
import UIKit

/// Every color in the app, named for what it is for. Pages use these names and never a color itself,
/// so the whole app changes here. The first value is for a light iPhone, the second for a dark one.
///
/// No words ever sit on red. Red is for small marks that mean something, and for the few words that are a warning.
extension Color {
    /// The page, and the words on it.
    static let paper = Color(0xF5F5F4, 0x17181A)
    static let ink = Color(0x1B1C1E, 0xDEDEDB)
    /// Dates, hints and anything that can wait.
    static let soft = Color(0x5F6266, 0x9A9DA1)
    /// Lines between things on the page.
    static let line = Color(0xD3D4D6, 0x34363A)

    /// A block that stands on the page, such as one post in the feed. Its words are ink, its edge is line.
    static let card = Color(0xFFFFFF, 0x202225)
    /// What a run of cards stands on, a shade off the page so their edges show.
    static let ground = Color(0xE9EAEA, 0x111214)

    /// The panel at the bottom, and the words on it.
    static let panel = Color(0xE5E6E7, 0x232528)
    static let panelInk = Color(0x1B1C1E, 0xDEDEDB)
    static let panelLine = Color(0xC6C8CA, 0x3D4044)
    /// The cursor.
    static let panelMark = Color(0xC92A37, 0xEE6068)

    /// The main button on the panel, and its label.
    static let button = Color(0x1B1C1E, 0xDEDEDB)
    static let buttonInk = Color(0xF5F5F4, 0x17181A)
    /// A small button on the page that is switched on, such as props.
    static let on = Color(0x1B1C1E, 0xDEDEDB)
    static let onInk = Color(0xF5F5F4, 0x17181A)

    /// My own chat messages.
    static let said = Color(0x1B1C1E, 0x3A3E43)
    static let saidInk = Color(0xF5F5F4, 0xDEDEDB)

    /// The one color that means something: the blank being filled in, a limit, signing.
    static let mark = Color(0xC92A37, 0xEE6068)

    /// The tile of each market, and the white picture or number on it. Nothing else uses these, so a color says
    /// which market and never good or bad. White on each can be read: at least 4.8 to 1.
    static let marketNasdaq = Color(0x2D6D7A, 0x337B8A)
    static let marketSP = Color(0x456697, 0x4E73AA)
    static let marketDow = Color(0x6F635C, 0x7D7068)
    static let marketRussell = Color(0x745A92, 0x8166A1)
    static let marketGold = Color(0x7D6208, 0x8A6D0A)
    static let marketSilver = Color(0x5F656C, 0x6C7379)
    static let marketOil = Color(0x373C44, 0x4C535C)
    static let marketGas = Color(0x8D5A2D, 0x9E6532)
    static let marketInk = Color(0xFFFFFF, 0xFFFFFF)
    /// The thin edge that keeps a dark tile apart from a dark page. Only drawn at night.
    static let marketEdge = Color.white.opacity(0.22)

    private init(_ light: UInt32, _ dark: UInt32) {
        self.init(
            uiColor: UIColor { phone in
                let hex = phone.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat(hex >> 16 & 255) / 255,
                    green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255,
                    alpha: 1
                )
            }
        )
    }
}

/// A row to look at twice: a trade outside the plan, or a day a limit was broken. A red bar stands at its left edge.
struct Marked: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) { if on { Color.mark.frame(width: 6).accessibilityHidden(true) } }
    }
}

/// How much of an account's room is left.
struct RoomBar: View {
    /// From 0 to 1.
    let left: Double

    var body: some View {
        Color.line
            .overlay { Color.ink.scaleEffect(x: min(1, max(0, left)), anchor: .leading) }
            .frame(height: 6)
            .accessibilityHidden(true)
    }
}

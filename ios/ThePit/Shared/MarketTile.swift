import SwiftUI

/// What a futures contract follows. A micro and its full size follow the same thing and share a tile.
enum MarketFamily: CaseIterable {
    case nasdaq, sp, dow, russell, gold, silver, oil, gas

    /// Nil for a market the app doesn't know, such as one typed by hand.
    init?(market: String) {
        let code = market.trimmingCharacters(in: .whitespaces).uppercased()
        guard let family = Self.allCases.first(where: { $0.codes.contains(code) }) else { return nil }
        self = family
    }

    /// The micro first, then the full size.
    var codes: [String] {
        switch self {
        case .nasdaq: ["MNQ", "NQ"]
        case .sp: ["MES", "ES"]
        case .dow: ["MYM", "YM"]
        case .russell: ["M2K", "RTY"]
        case .gold: ["MGC", "GC"]
        case .silver: ["SIL", "SI"]
        case .oil: ["MCL", "CL"]
        case .gas: ["MNG", "NG"]
        }
    }

    /// What traders call it, for when the code alone says too little.
    var name: String {
        switch self {
        case .nasdaq: "Nasdaq"
        case .sp: "S&P"
        case .dow: "Dow"
        case .russell: "Russell"
        case .gold: "gold"
        case .silver: "silver"
        case .oil: "oil"
        case .gas: "gas"
        }
    }

    /// "Micro Nasdaq" for MNQ and "Nasdaq" for NQ. Nil for a market the app doesn't know.
    static func fullName(of market: String) -> String? {
        guard let family = MarketFamily(market: market) else { return nil }
        let code = market.trimmingCharacters(in: .whitespaces).uppercased()
        return code == family.codes[0] ? "Micro \(family.name)" : family.name.capitalizedFirst
    }

    var color: Color {
        switch self {
        case .nasdaq: .marketNasdaq
        case .sp: .marketSP
        case .dow: .marketDow
        case .russell: .marketRussell
        case .gold: .marketGold
        case .silver: .marketSilver
        case .oil: .marketOil
        case .gas: .marketGas
        }
    }

    /// An index is known by its number. It is set in our own type, because the indexes' logos are trademarks.
    var number: String? {
        switch self {
        case .nasdaq: "100"
        case .sp: "500"
        case .dow: "30"
        case .russell: "2K"
        case .gold, .silver, .oil, .gas: nil
        }
    }

    /// The drawing in Assets for what can be held or burned.
    var drawing: String? {
        switch self {
        case .gold: "gold"
        case .silver: "silver"
        case .oil: "oil"
        case .gas: "gas"
        case .nasdaq, .sp, .dow, .russell: nil
        }
    }
}

/// The small colored square that says which market a row is about. One in a row, always beside the market's name,
/// so VoiceOver skips it. Never on Today's number, in the check-in or in the sentence that logs a trade.
struct MarketTile: View {
    let market: String
    var size: CGFloat = 36
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let family = MarketFamily(market: market)
        mark(of: family)
            .frame(width: size, height: size)
            .foregroundStyle(family == nil ? Color.onInk : .marketInk)
            .background(family?.color ?? .on)
            .overlay {
                if scheme == .dark { Rectangle().strokeBorder(Color.marketEdge, lineWidth: 1) }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(of family: MarketFamily?) -> some View {
        if let drawing = family?.drawing {
            Image(drawing).resizable().scaledToFit().frame(width: size * 0.58, height: size * 0.58)
        } else {
            TileWords(text: family?.number ?? String(market.prefix(2)).uppercased(), tile: size)
        }
    }
}

/// An account's size in an outlined square, such as "50K". It stands where a firm's logo would, until the firm
/// says in writing that the app may show it.
struct AccountTile: View {
    /// At most four letters, such as "50K". `shortSize` makes it from dollars.
    let label: String
    var size: CGFloat = 36

    var body: some View {
        TileWords(text: label, tile: size)
            .foregroundStyle(Color.ink)
            .frame(width: size, height: size)
            .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
            .accessibilityHidden(true)
    }

    /// "50K", or the plain number under a thousand.
    static func shortSize(_ dollars: Int) -> String {
        dollars < 1_000 ? "\(dollars)" : "\(dollars / 1_000)K"
    }
}

/// A few letters or digits that fit inside a tile.
private struct TileWords: View {
    let text: String
    let tile: CGFloat

    var body: some View {
        Text(text)
            .font(.pitBold(tile * 0.39))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, tile * 0.08)
    }
}

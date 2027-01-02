import Foundation

/// What I can add to a trade afterwards. Logging never asks for it.
struct TradeDetails: Codable, Equatable {
    var entry: Double?
    var exit: Double?
    /// Dollars at risk when the trade went on.
    var risk: Int?

    var isEmpty: Bool { entry == nil && exit == nil && risk == nil }

    /// "21,450.25 to 21,431"
    var prices: String? {
        switch (entry, exit) {
        case (let entry?, let exit?): "\(entry.price) to \(exit.price)"
        case (let entry?, nil): "in at \(entry.price)"
        case (nil, let exit?): "out at \(exit.price)"
        case (nil, nil): nil
        }
    }
}

extension Trade {
    /// What it made for every dollar risked. Losing exactly the risk is -1.
    var multiple: Double? {
        guard let risk = details?.risk, risk > 0 else { return nil }
        return Double(result) / Double(risk)
    }
}

extension Double {
    /// "21,450.25", without zeros nobody typed.
    var price: String {
        formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...5)))
    }

    /// "+1.5R", "−1R", "0R"
    var multiple: String {
        let size = abs(self).formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...1)))
        if size == "0" { return "0R" }
        return (self > 0 ? "+" : "−") + size + "R"
    }

    /// Reads a typed price. Some keyboards have a comma where others have a point.
    init?(typedPrice text: String) {
        guard let price = Double(Self.withPoint(text)), price > 0 else { return nil }
        self = price
    }

    /// A comma only groups digits in "21,450.25" and "21,450". In "21450,25" it stands for the point.
    private static func withPoint(_ text: String) -> String {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let isGrouping = text.contains(".") || parts.dropFirst().allSatisfy { $0.count == 3 }
        return parts.joined(separator: isGrouping ? "" : ".")
    }
}

import Foundation

extension TradingDay: Comparable, Hashable {
    private static var newYork: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    /// Noon in New York on this day.
    var middle: Date { Self.newYork.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }

    static func < (a: TradingDay, b: TradingDay) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    func hash(into hasher: inout Hasher) {
        hasher.combine(year); hasher.combine(month); hasher.combine(day)
    }

    /// Monday to Friday of this day's week.
    var week: [TradingDay] {
        (0..<5).map { TradingDay(Self.newYork.date(byAdding: .day, value: $0 - (weekday - 2), to: middle)!) }
    }

    /// The trading day before this one. Fridays come before Mondays.
    var previous: TradingDay {
        TradingDay(Self.newYork.date(byAdding: .day, value: weekday == 2 ? -3 : -1, to: middle)!)
    }

    /// "Dec 28"
    var short: String {
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.abbreviated).day()
        style.timeZone = Self.newYork.timeZone
        return middle.formatted(style)
    }

    var shortName: String { String(name.prefix(3)) }
}

extension Int {
    /// "+$220", "−$150", "$0"
    var signedDollars: String { self == 0 ? "$0" : (self > 0 ? "+" : "−") + abs(self).dollars }
    /// Dollars that may be below zero: a funded account can start at $0 and go under.
    var balance: String { self < 0 ? "−" + abs(self).dollars : dollars }
    var times: String {
        switch self {
        case 1: "once"
        case 2: "twice"
        default: "\(self) times"
        }
    }
    func of(_ one: String) -> String { "\(self) \(self == 1 ? one : one + "s")" }
}

import Foundation

extension TradingDay {
    /// The trading day after this one.
    var next: TradingDay {
        // Noon tomorrow. On a Friday that is Saturday, which belongs to Monday.
        TradingDay(middle.addingTimeInterval(24 * 3600))
    }

    /// Every trading day of this day's month, first to last.
    var wholeMonth: [TradingDay] {
        var days = [self]
        while let first = days.first, first.previous.month == month { days.insert(first.previous, at: 0) }
        while let last = days.last, last.next.month == month { days.append(last.next) }
        return days
    }

    /// "January"
    var monthName: String {
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.wide)
        style.timeZone = TimeZone(identifier: "America/New_York")!
        return middle.formatted(style)
    }
}

/// One month of closed days, as Days draws it.
struct JournalMonth {
    enum Mark { case kept, broke, noTrade }

    let days: [TradingDay]
    private let closings: [TradingDay: Closing]

    init(of day: TradingDay, closings: [Closing]) {
        days = day.wholeMonth
        self.closings = Dictionary(
            closings.filter { $0.day.year == day.year && $0.day.month == day.month }.map { ($0.day, $0) },
            uniquingKeysWith: { _, newest in newest }
        )
    }

    var name: String { days[0].monthName }
    var closed: Int { closings.count }
    var kept: Int { closings.values.filter(\.keptLimits).count }

    /// Empty squares before the first day, so it stands under its own weekday. Monday is weekday 2.
    var blanks: Int { days[0].weekday - 2 }

    /// The days as rows of five, Monday to Friday. Nil stands for a square outside this month.
    var weeks: [[TradingDay?]] {
        var squares = Array(repeating: TradingDay?.none, count: blanks) + days.map(Optional.some)
        while !squares.count.isMultiple(of: 5) { squares.append(nil) }
        return stride(from: 0, to: squares.count, by: 5).map { Array(squares[$0..<$0 + 5]) }
    }

    /// Nil for a day that was never closed.
    func mark(_ day: TradingDay) -> Mark? {
        guard let closing = closings[day] else { return nil }
        guard closing.traded else { return .noTrade }
        return closing.keptLimits ? .kept : .broke
    }
}

/// A month's trades, added up.
struct TradeTotals: Equatable {
    let result: Int
    let won: Int
    let inPlan: Int
    let all: Int

    init(_ trades: [Trade]) {
        result = trades.net
        won = trades.filter { $0.result > 0 }.count
        inPlan = trades.filter(\.inPlan).count
        all = trades.count
    }
}

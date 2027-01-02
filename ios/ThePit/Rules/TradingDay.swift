import Foundation

/// Futures days run from 6:00 PM to 5:00 PM New York time, so an evening belongs to the next day,
/// and Friday evening through Sunday belongs to Monday.
struct TradingDay: Codable, Equatable {
    let year: Int, month: Int, day: Int, weekday: Int

    private static var newYork: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    init(_ now: Date = Clock.now) {
        let calendar = Self.newYork
        var date = now
        if calendar.component(.hour, from: now) >= 18 { date = calendar.date(byAdding: .day, value: 1, to: date)! }
        while calendar.isDateInWeekend(date) { date = calendar.date(byAdding: .day, value: 1, to: date)! }
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
        weekday = parts.weekday!
    }

    var name: String {
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][weekday - 1]
    }

    private var noon: Date {
        Self.newYork.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// New York stock trading ends at 4:00 PM. Futures go on, but for most people the day is done.
    func newYorkHasClosed(at now: Date = Clock.now) -> Bool {
        let close = DateComponents(year: year, month: month, day: day, hour: 16)
        return now >= Self.newYork.date(from: close)!
    }

    func isDayBefore(_ other: TradingDay) -> Bool {
        Self.newYork.dateComponents([.day], from: noon, to: other.noon).day == 1
    }
}

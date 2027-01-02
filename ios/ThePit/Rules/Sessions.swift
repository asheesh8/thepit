import Foundation

/// The three sessions traders mark highs and lows from, by the opening hours of each city's own stock exchange.
/// Hours are kept in local time, so the weeks when only one side has changed its clocks come out right.
enum Session: String, CaseIterable {
    case asia = "Asia"
    case london = "London"
    case newYork = "New York"

    struct Hours: Equatable {
        let opens: Date
        let closes: Date
    }

    private var calendar: Calendar {
        switch self {
        case .asia: Self.tokyoCalendar
        case .london: Self.londonCalendar
        case .newYork: Self.newYorkCalendar
        }
    }

    private static let tokyoCalendar = calendar(in: "Asia/Tokyo")
    private static let londonCalendar = calendar(in: "Europe/London")
    private static let newYorkCalendar = calendar(in: "America/New_York")

    private static func calendar(in zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    /// Minutes after local midnight.
    private var usual: (opens: Int, closes: Int) {
        switch self {
        case .asia: (9 * 60, 15 * 60 + 30)
        case .london: (8 * 60, 16 * 60 + 30)
        case .newYork: (9 * 60 + 30, 16 * 60)
        }
    }

    /// Weekdays each exchange is shut in 2027, from the exchanges' own calendars. Days after 2027 count as open.
    private var shut: String {
        switch self {
        case .asia: "1/1 1/11 2/11 2/23 3/22 4/29 5/3 5/4 5/5 7/19 8/11 9/20 9/23 10/11 11/3 11/23 12/31"
        case .london: "1/1 3/26 3/29 5/3 5/31 8/30 12/27 12/28"
        case .newYork: "1/1 1/18 2/15 3/26 5/31 6/18 7/5 9/6 11/25 12/24"
        }
    }

    /// Minutes after local midnight when it closes early, on the few days of 2027 it does.
    private func earlyClose(_ monthAndDay: String) -> Int? {
        switch (self, monthAndDay) {
        case (.london, "12/24"), (.london, "12/31"): 12 * 60 + 30
        case (.newYork, "11/26"): 13 * 60
        default: nil
        }
    }

    /// The hours on the local date that holds `date`, or nil on a weekend or holiday.
    func hours(on date: Date) -> Hours? {
        if calendar.isDateInWeekend(date) { return nil }

        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return nil }
        let monthAndDay = "\(month)/\(day)"
        var closes = usual.closes
        if parts.year == 2027 {
            let isHoliday = shut.split(separator: " ").contains { $0 == monthAndDay }
            if isHoliday { return nil }
            closes = earlyClose(monthAndDay) ?? closes
        }
        guard let opening = time(usual.opens, on: date), let closing = time(closes, on: date) else { return nil }
        return Hours(opens: opening, closes: closing)
    }

    private func time(_ minutesAfterMidnight: Int, on date: Date) -> Date? {
        let hour = minutesAfterMidnight / 60
        let minute = minutesAfterMidnight % 60
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)
    }

    /// Its hours if it is open at that moment, and nil if it isn't.
    func openHours(at now: Date) -> Hours? {
        guard let hours = hours(on: now) else { return nil }
        let isOpen = hours.opens <= now && now < hours.closes
        return isOpen ? hours : nil
    }

    /// The next time it opens, however many closed days come first.
    func next(after now: Date) -> Hours {
        for daysAhead in 0..<14 {
            guard let date = calendar.date(byAdding: .day, value: daysAhead, to: now) else { continue }
            if let hours = hours(on: date), hours.opens > now { return hours }
        }
        preconditionFailure("No exchange is shut for two weeks")
    }

    /// The hours that belong to a futures day. Tokyo's Monday morning is New York's Sunday evening, and that
    /// evening already belongs to Monday's futures day.
    func hours(in day: TradingDay) -> Hours? {
        let noon = DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)
        return calendar.date(from: noon).flatMap { hours(on: $0) }
    }
}

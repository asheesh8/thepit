import Foundation

/// The three sessions traders mark highs and lows from, by the opening hours of each city's own stock exchange.
/// Hours are kept in local time, so the weeks when only one side has changed its clocks come out right.
enum Session: String, CaseIterable {
    case asia = "Asia", london = "London", newYork = "New York"

    struct Hours: Equatable { let opens: Date, closes: Date }

    private static let calendars = Dictionary(uniqueKeysWithValues: allCases.map { session in
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: session == .asia ? "Asia/Tokyo" : session == .london ? "Europe/London" : "America/New_York")!
        return (session, calendar)
    })

    private var calendar: Calendar { Self.calendars[self]! }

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

    private func early(_ day: String) -> Int? {
        switch (self, day) {
        case (.london, "12/24"), (.london, "12/31"): 12 * 60 + 30
        case (.newYork, "11/26"): 13 * 60
        default: nil
        }
    }

    /// The hours on the local date that holds `date`, or nil on a weekend or holiday.
    func hours(on date: Date) -> Hours? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date), day = "\(parts.month!)/\(parts.day!)"
        if calendar.isDateInWeekend(date) || parts.year == 2027 && shut.split(separator: " ").contains(Substring(day)) { return nil }
        func at(_ minutes: Int) -> Date { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date)! }
        return Hours(opens: at(usual.opens), closes: at(parts.year == 2027 ? early(day) ?? usual.closes : usual.closes))
    }

    func isOpen(at now: Date) -> Hours? { hours(on: now).flatMap { $0.opens <= now && now < $0.closes ? $0 : nil } }

    /// The next time it opens, however many closed days come first.
    func next(after now: Date) -> Hours {
        for days in 0..<14 {
            if let hours = hours(on: calendar.date(byAdding: .day, value: days, to: now)!), hours.opens > now { return hours }
        }
        preconditionFailure("No exchange is shut for two weeks")
    }

    /// The hours that belong to a futures day. Tokyo's Monday morning is New York's Sunday evening, which is Monday's too.
    func hours(in day: TradingDay) -> Hours? {
        hours(on: calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!)
    }
}

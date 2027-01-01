import Foundation

/// Where things stand in one futures day, from 0 at 6 PM in New York to 1 at the next 6 PM.
/// The session clock is drawn from this.
struct FuturesDayScale {
    let day: TradingDay

    private static let newYork: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    /// Read from the clock on the wall, so the days when New York changes its clocks still fill the scale.
    func position(of date: Date) -> Double {
        let minutesInDay = 24 * 60
        let wallClock = Self.newYork.dateComponents([.hour, .minute], from: date)
        let minutesAfterMidnight = (wallClock.hour ?? 0) * 60 + (wallClock.minute ?? 0)
        let minutesAfterSixPM = (minutesAfterMidnight + 6 * 60) % minutesInDay
        return Double(minutesAfterSixPM) / Double(minutesInDay)
    }

    /// Nil over a weekend, when the scale already shows Monday but the market hasn't reached it.
    func positionOfNow(_ now: Date) -> Double? {
        // Six hours after 6 PM is midnight, so a moment six hours later has the futures day's own date.
        let sixHoursLater = now + 6 * 3600
        let date = Self.newYork.dateComponents([.year, .month, .day], from: sixHoursLater)
        let isThisDay = date.year == day.year && date.month == day.month && date.day == day.day
        return isThisDay ? position(of: now) : nil
    }

    /// Nil for a session that doesn't open this day.
    func range(of session: Session) -> ClosedRange<Double>? {
        guard let hours = session.hours(in: day) else { return nil }
        return position(of: hours.opens)...position(of: hours.closes)
    }

    /// The session whose hours hold this place in the day. London and New York overlap, and then `preferred` wins.
    func session(at position: Double, preferred: Session) -> Session? {
        // About 20 minutes at each end, so the tip of an arc is easy to tap.
        let slack = 0.015
        let sessions = Session.allCases.filter { session in
            guard let range = range(of: session) else { return false }
            return position >= range.lowerBound - slack && position <= range.upperBound + slack
        }
        return sessions.contains(preferred) ? preferred : sessions.first
    }

    /// 6 PM, midnight, 6 AM and noon in New York, for the labels a quarter of the day apart.
    var quarters: [Date] {
        let noonParts = DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)
        guard let noon = Self.newYork.date(from: noonParts) else { return [] }
        return [-18, -12, -6, 0].compactMap { hours in
            Self.newYork.date(byAdding: .hour, value: hours, to: noon)
        }
    }
}

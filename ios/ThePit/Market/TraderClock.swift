import Foundation

/// Writes times and waits in words, on the trader's own clock.
struct TraderClock {
    let now: Date
    let zone: TimeZone

    /// "8:30 AM"
    func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        return date.formatted(style)
    }

    /// A time in two parts: "8:05" and "AM". The second is nil when the iPhone uses 24 hours.
    typealias TimeInParts = (digits: String, amOrPM: String?)

    /// Large in the middle of the session clock, with a small AM or PM after it.
    var timeNow: TimeInParts { timeInParts(now) }

    private func timeInParts(_ date: Date) -> TimeInParts {
        // Asking the formatter to leave AM and PM out gives "08:05", so the two are taken apart here.
        let text = time(date)
        guard let first = text.firstIndex(where: \.isNumber), let last = text.lastIndex(where: \.isNumber) else {
            return (text, nil)
        }
        var rest = text
        rest.removeSubrange(first...last)
        rest = rest.trimmingCharacters(in: .whitespaces)
        return (String(text[first...last]), rest.isEmpty ? nil : rest)
    }

    /// "3:00 to 11:30 AM", or "9:30 AM to 4:00 PM" when the two halves of the day differ.
    func span(from start: Date, to end: Date) -> String {
        let first = timeInParts(start)
        let isSameHalf = first.amOrPM == timeInParts(end).amOrPM
        return "\(isSameHalf ? first.digits : time(start)) to \(time(end))"
    }

    /// "6 PM"
    func hour(_ date: Date) -> String {
        var style = Date.FormatStyle().hour()
        // India and a few others are half an hour off, so the hour alone would be wrong there.
        let isOnTheHour = zone.secondsFromGMT(for: date) % 3600 == 0
        if !isOnTheHour { style = style.minute() }
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "Jan 27"
    func shortDate(_ date: Date) -> String {
        // The app's words are in English, whatever the iPhone's region.
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.abbreviated).day()
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "today", "tomorrow", "Monday", or "Wednesday, January 27" when that is more than a week away.
    func dayInWords(_ date: Date) -> String {
        switch daysUntil(date) {
        case 0: return "today"
        case 1: return "tomorrow"
        case let days:
            var style = Date.FormatStyle().weekday(.wide)
            if days > 6 { style = style.month(.wide).day() }
            style.timeZone = zone
            return date.formatted(style)
        }
    }

    /// "today at 8:30 AM", "tomorrow at 8:30 AM", "Monday", or "January 27" when that is more than a week away.
    func shortDayInWords(_ date: Date) -> String {
        let days = daysUntil(date)
        if days < 2 { return "\(dayInWords(date)) at \(time(date))" }
        if days < 7 { return dayInWords(date) }
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.wide).day()
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "at 8:30 AM", "tomorrow at 8:30 AM", "Monday at 9:30 AM"
    func dayAndTime(_ date: Date) -> String {
        if daysUntil(date) == 0 { return "at \(time(date))" }
        return "\(dayInWords(date)) at \(time(date))"
    }

    /// "1 minute", "40 minutes", "1 hour 20 minutes"
    func wait(until date: Date) -> String {
        let wait = hoursAndMinutes(until: date)
        var words: [String] = []
        if wait.hours > 0 { words.append(wait.hours == 1 ? "1 hour" : "\(wait.hours) hours") }
        if wait.minutes > 0 { words.append(wait.minutes == 1 ? "1 minute" : "\(wait.minutes) minutes") }
        return words.joined(separator: " ")
    }

    /// "40 min", "1 h 20 min". It never breaks over two lines, which would leave "1 h" and "20 min" apart.
    func shortWait(until date: Date) -> String {
        let wait = hoursAndMinutes(until: date)
        var words: [String] = []
        if wait.hours > 0 { words.append("\(wait.hours)\u{A0}h") }
        if wait.minutes > 0 { words.append("\(wait.minutes)\u{A0}min") }
        return words.joined(separator: "\u{A0}")
    }

    private func hoursAndMinutes(until date: Date) -> (hours: Int, minutes: Int) {
        let exactMinutes = date.timeIntervalSince(now) / 60
        // Rounded up, so the last minute reads "1 minute" and never "0 minutes".
        let minutes = max(1, Int(exactMinutes.rounded(.up)))
        return (minutes / 60, minutes % 60)
    }

    private func daysUntil(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let today = calendar.startOfDay(for: now)
        let thatDay = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: today, to: thatDay).day ?? 0
    }
}

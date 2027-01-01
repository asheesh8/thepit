import Foundation

/// The one line about the market on Today, and the one in the check-in. At most one thing at a time.
struct Market {
    let day: TradingDay
    let now: Date
    /// Times are shown on the trader's own clock.
    var zone = TimeZone.current

    private static let hour: TimeInterval = 3600

    /// A big release within the hour, or one that came out in the last 15 minutes. It goes ahead of everything else.
    var urgent: String? {
        let big = Releases.on(day).filter(\.kind.isBig)
        if let next = big.first(where: { $0.at > now && $0.at <= now + Self.hour }) { return "\(next.kind.name) in \(wait(next.at)), at \(time(next.at))." }
        if let last = big.last(where: { $0.at <= now && now < $0.at + 15 * 60 }) { return "\(last.kind.name) came out at \(time(last.at))." }
        return nil
    }

    /// What Today shows: news that's close, then a session about to open, then news later on, then where the day is.
    var line: String {
        if let urgent { return urgent }
        let next = Session.allCases.map { (session: $0, opens: $0.next(after: now).opens) }.min { $0.opens < $1.opens }!
        if next.opens <= now + 2 * Self.hour { return "\(next.session.rawValue) opens in \(wait(next.opens))." }
        if let ahead { return ahead }
        for session in Session.allCases.reversed() {
            if let hours = session.isOpen(at: now) { return "\(session.rawValue) is open until \(time(hours.closes))." }
        }
        return "\(next.session.rawValue) opens \(when(next.opens))."
    }

    /// Whether there's big news today. Nil past the end of the lists.
    private var news: String? {
        if let urgent { return urgent }
        return ahead ?? (Releases.on(day).contains(where: \.kind.isBig) ? "Today’s big news is out." : Releases.knows(day) ? "No big news today." : nil)
    }

    /// Today in words, where the strip would be too small to read.
    var row: String {
        if let urgent { return urgent }
        let next = next, soon = !next.closes && next.at <= now + 2 * Self.hour
        return [news, "\(next.session.rawValue) \(next.closes ? "closes" : "opens") \(soon ? "in \(wait(next.at))" : when(next.at))."].compactMap { $0 }.joined(separator: " ")
    }

    /// What VoiceOver says for the strip.
    var stripSpoken: String { [news, spoken].compactMap { $0 }.joined(separator: " ") }

    /// "The next big one. 2:00 PM, then the Fed’s news conference at 2:30 PM."
    func nextDetail(_ next: [Release]) -> String {
        let times = next.enumerated().map { $0.offset == 0 ? time($0.element.at) : "then \($0.element.kind.midSentence) at \(time($0.element.at))" }
        return "The next big one. \(times.joined(separator: ", "))."
    }

    // MARK: The session clock

    /// Whichever session opens or closes first from now.
    var next: (session: Session, at: Date, closes: Bool) {
        let opens = Session.allCases.map { (session: $0, at: $0.next(after: now).opens, closes: false) }
        let closes = Session.allCases.compactMap { session in session.isOpen(at: now).map { (session: session, at: $0.closes, closes: true) } }
        return (closes + opens).min { $0.at < $1.at }!
    }

    /// In the middle of the clock: "1 h 23 min of London left", "London opens in 40 min", "Asia opens tomorrow".
    var short: String {
        let next = next, name = next.session.rawValue
        if next.closes { return "\(wait(next.at, short: true)) of \(name) left" }
        if next.at <= now + 12 * Self.hour { return "\(name) opens in \(wait(next.at, short: true))" }
        return "\(name) opens \(when(next.at).components(separatedBy: " at ")[0])"
    }

    /// "10:07", as the phone's own clock would say it.
    var clock: String {
        var style = Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()
        style.timeZone = zone
        return now.formatted(style)
    }

    /// The same, as VoiceOver says it.
    var spoken: String {
        let next = next, name = next.session.rawValue
        if next.closes { return "\(name) is open for \(wait(next.at)) more." }
        return "\(name) opens \(next.at <= now + 12 * Self.hour ? "in \(wait(next.at))" : when(next.at))."
    }

    /// "to 11:30 AM" while it's open, "from 9:30 AM" before that, and "Closed" after it or on a holiday.
    func fact(_ session: Session) -> String {
        if let hours = session.isOpen(at: now) { return "to \(time(hours.closes))" }
        if let hours = session.hours(in: day), now < hours.opens { return "from \(time(hours.opens))" }
        return "Closed"
    }

    /// How far through the futures day it is, from 0 at 6 PM in New York to 1 at the next 6 PM.
    static func part(_ date: Date) -> Double {
        let parts = newYork.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour! * 60 + parts.minute! + 6 * 60) % (24 * 60)) / (24 * 60)
    }

    /// Nil over a weekend, when the clock already shows Monday but the market hasn't reached it.
    var hand: Double? {
        // Six hours on, 6 PM is midnight, so the futures day has the same date as the calendar.
        let date = Self.newYork.dateComponents([.year, .month, .day], from: Self.newYork.date(byAdding: .hour, value: 6, to: now)!)
        return date == DateComponents(year: day.year, month: day.month, day: day.day) ? Self.part(now) : nil
    }

    /// Nil for a session that doesn't open today.
    func bar(_ session: Session) -> ClosedRange<Double>? { session.hours(in: day).map { Self.part($0.opens)...Self.part($0.closes) } }

    /// The four hours written on the clock, a quarter of the day apart, on the trader's own clock.
    var quarters: [String] {
        let noon = Self.newYork.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
        return [-18, -12, -6, 0].map { hours in
            let date = Self.newYork.date(byAdding: .hour, value: hours, to: noon)!
            var style = Date.FormatStyle().hour()
            // India and a few others are half an hour off.
            if zone.secondsFromGMT(for: date) % 3600 != 0 { style = style.minute() }
            style.timeZone = zone
            return date.formatted(style)
        }
    }

    private static let newYork: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    /// Big news still to come this futures day, however far off.
    var ahead: String? { Releases.bigAhead(on: day, now: now).map { "\($0.kind.name) is \(when($0.at))." } }

    /// In the check-in, next to the setup question, only on a day with big news ahead.
    var warning: String? { ahead.map { $0 + " Stops can slip." } }

    func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "Friday, January 15", the futures day's own name wherever the trader is.
    var dayName: String { "\(day.name), \(Self.months[day.month - 1]) \(day.day)" }
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    /// "Jan 27" on the trader's own clock.
    func date(_ date: Date) -> String {
        // The app's words are in English, whatever the iPhone's region.
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.abbreviated).day()
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "at 8:30 AM", "tomorrow at 8:30 AM", "Monday at 9:30 AM"
    func when(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day!
        if days == 0 { return "at \(time(date))" }
        if days == 1 { return "tomorrow at \(time(date))" }
        var style = Date.FormatStyle().weekday(.wide)
        if days > 6 { style = style.month(.wide).day() }
        style.timeZone = zone
        return "\(date.formatted(style)) at \(time(date))"
    }

    /// "1 minute", "40 minutes", "1 hour 20 minutes"
    private func wait(_ date: Date, short: Bool = false) -> String {
        let minutes = max(1, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        let parts = [(minutes / 60, "hour", "h"), (minutes % 60, "minute", "min")].filter { $0.0 > 0 }
        return parts.map { short ? "\($0.0) \($0.2)" : "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: " ")
    }
}

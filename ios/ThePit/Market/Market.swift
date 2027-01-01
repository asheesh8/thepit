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

    /// The row on Today: whether there's big news, then the next session to open or close.
    var row: String {
        if let urgent { return urgent }
        let news = ahead ?? (Releases.on(day).contains(where: \.kind.isBig) ? "Today’s big news is out." : Releases.knows(day) ? "No big news today." : nil)
        let opening = Session.allCases.map { (session: $0, opens: $0.next(after: now).opens) }.min { $0.opens < $1.opens }!
        let closing = Session.allCases.compactMap { session in session.isOpen(at: now).map { (session: session, closes: $0.closes) } }.min { $0.closes < $1.closes }
        var next = opening.opens <= now + 2 * Self.hour ? "\(opening.session.rawValue) opens in \(wait(opening.opens))." : "\(opening.session.rawValue) opens \(when(opening.opens))."
        if let closing, closing.closes <= opening.opens { next = "\(closing.session.rawValue) closes \(when(closing.closes))." }
        return [news, next].compactMap { $0 }.joined(separator: " ")
    }

    /// A session on the news page, in words: "Open, closes 11:30 AM", or its hours, or that it's closed today.
    func says(_ session: Session) -> (text: String, open: Bool) {
        if let hours = session.isOpen(at: now) { return ("Open, closes \(time(hours.closes))", true) }
        return (session.hours(in: day).map { "\(time($0.opens)) to \(time($0.closes))" } ?? "Closed today", false)
    }

    /// Big news still to come this futures day, however far off.
    var ahead: String? { Releases.bigAhead(on: day, now: now).map { "\($0.kind.name) is \(when($0.at))." } }

    /// In the check-in, next to the setup question, only on a day with big news ahead.
    var warning: String? { ahead.map { $0 + " Stops can slip." } }

    func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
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
    private func wait(_ date: Date) -> String {
        let minutes = max(1, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        let parts = [(minutes / 60, "hour"), (minutes % 60, "minute")].filter { $0.0 > 0 }
        return parts.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: " ")
    }
}

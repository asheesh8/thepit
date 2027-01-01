import Foundation

/// What the app says about the market at one moment: the news, and which session opens or closes next.
struct Market {
    let day: TradingDay
    let now: Date
    let clock: TraderClock

    init(day: TradingDay, now: Date, zone: TimeZone = .current) {
        self.day = day
        self.now = now
        clock = TraderClock(now: now, zone: zone)
    }

    private static let hour: TimeInterval = 60 * 60

    // MARK: News

    /// From an hour before a big release until it's out. Today makes room for it.
    var urgent: String? {
        guard let next = Releases.nextBig(on: day, now: now), next.at <= now + Self.hour else { return nil }
        return "\(next.kind.name) in \(clock.wait(until: next.at)), at \(clock.time(next.at))."
    }

    /// In the check-in, next to the setup question, only on a day with big news ahead.
    var warning: String? {
        guard let bigNewsAhead else { return nil }
        return "\(bigNewsAhead) Stops can slip."
    }

    /// Big news still to come this futures day, however far off.
    private var bigNewsAhead: String? {
        guard let release = Releases.nextBig(on: day, now: now) else { return nil }
        return "\(release.kind.name) is \(clock.dayAndTime(release.at))."
    }

    /// The row under the session clock: "CPI, today at 8:30 AM", "The Fed decision, January 27".
    var nextBigNews: String {
        let next = Releases.nextBig(on: day, now: now) ?? Releases.nextBigDay(after: day, now: now).first
        guard let next else { return "I don’t have the dates yet." }
        return "\(next.kind.name), \(clock.shortDayInWords(next.at))"
    }

    /// "The next big one. 2:00 PM, then the Fed’s news conference at 2:30 PM."
    func describeNextBigOne(_ releases: [Release]) -> String {
        guard let first = releases.first else { return "" }
        var sentence = "The next big one. \(clock.time(first.at))"
        for release in releases.dropFirst() {
            sentence += ", then \(release.kind.midSentence) at \(clock.time(release.at))"
        }
        return sentence + "."
    }

    // MARK: Sessions

    /// A session opening or closing.
    struct Turn {
        enum Kind { case opens, closes }
        let session: Session
        let kind: Kind
        let at: Date
    }

    /// Whichever session opens or closes first from now.
    private var nextTurn: Turn {
        let openings = Session.allCases.map { session in
            Turn(session: session, kind: .opens, at: session.next(after: now).opens)
        }
        let closings = Session.allCases.compactMap { session in
            session.openHours(at: now).map { Turn(session: session, kind: .closes, at: $0.closes) }
        }
        return Self.earliest(closings + openings)
    }

    private static func earliest(_ turns: [Turn]) -> Turn {
        guard let first = turns.min(by: { $0.at < $1.at }) else {
            preconditionFailure("There is always a next opening")
        }
        return first
    }

    /// "to 11:30 AM" while it's open, "from 9:30 AM" before that, and "Closed" after it or on a holiday.
    func hoursInWords(_ session: Session) -> String {
        if let hours = session.openHours(at: now) { return "to \(clock.time(hours.closes))" }
        if let hours = session.hours(in: day), now < hours.opens { return "from \(clock.time(hours.opens))" }
        return "Closed"
    }

    /// In the middle of the session clock, after a tap on an arc: "London", and "3:00 to 11:30 AM" under it.
    func shortHours(_ session: Session) -> String {
        guard let hours = session.hours(in: day) else { return "\(session.rawValue)\nClosed" }
        return "\(session.rawValue)\n\(clock.span(from: hours.opens, to: hours.closes))"
    }

    /// The same for VoiceOver: "London, 3:00 AM to 11:30 AM", or "New York, closed" on a holiday.
    func wholeHours(_ session: Session) -> String {
        guard let hours = session.hours(in: day) else { return "\(session.rawValue), closed" }
        return "\(session.rawValue), \(clock.time(hours.opens)) to \(clock.time(hours.closes))"
    }

    /// The whole session clock for VoiceOver, which can't tap an arc.
    var spokenClock: String {
        let sessions = Session.allCases.map { wholeHours($0) + "." }
        return ([spokenCountdown] + sessions).joined(separator: " ")
    }

    /// In the middle of the session clock: "1 h 23 min of London left", "London opens in 40 min",
    /// "Asia opens tomorrow".
    var shortCountdown: String {
        let turn = nextTurn
        let name = turn.session.rawValue
        if turn.kind == .closes { return "\(clock.shortWait(until: turn.at)) of \(name) left" }
        if turn.at <= now + 12 * Self.hour { return "\(name) opens in \(clock.shortWait(until: turn.at))" }
        return "\(name) opens \(clock.dayInWords(turn.at))"
    }

    /// The same as a full sentence, for VoiceOver.
    var spokenCountdown: String {
        let turn = nextTurn
        let name = turn.session.rawValue
        if turn.kind == .closes { return "\(name) is open for \(clock.wait(until: turn.at)) more." }
        if turn.at <= now + 12 * Self.hour { return "\(name) opens in \(clock.wait(until: turn.at))." }
        return "\(name) opens \(clock.dayAndTime(turn.at))."
    }
}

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

    private static let minute: TimeInterval = 60
    private static let hour: TimeInterval = 60 * minute

    // MARK: News

    /// A big release within the hour, or one that came out in the last 15 minutes. It goes ahead of everything else.
    var urgent: String? {
        let bigReleases = Releases.on(day).filter(\.kind.isBig)
        if let next = bigReleases.first(where: { $0.at > now }), next.at <= now + Self.hour {
            return "\(next.kind.name) in \(clock.wait(until: next.at)), at \(clock.time(next.at))."
        }
        if let last = bigReleases.last(where: { $0.at <= now }), now < last.at + 15 * Self.minute {
            return "\(last.kind.name) came out at \(clock.time(last.at))."
        }
        return nil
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

    /// Nil past the end of the release lists, because then the app can't know that a day is quiet.
    private var todaysNews: String? {
        if let sentence = urgent ?? bigNewsAhead { return sentence }
        if Releases.on(day).contains(where: \.kind.isBig) { return "Today’s big news is out." }
        return Releases.knows(day) ? "No big news today." : nil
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

    private var nextOpening: Turn {
        let openings = Session.allCases.map { session in
            Turn(session: session, kind: .opens, at: session.next(after: now).opens)
        }
        return Self.earliest(openings)
    }

    /// Whichever session opens or closes first from now.
    private var nextTurn: Turn {
        let closings = Session.allCases.compactMap { session in
            session.openHours(at: now).map { Turn(session: session, kind: .closes, at: $0.closes) }
        }
        return Self.earliest(closings + [nextOpening])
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

    // MARK: Today

    /// News and sessions in words, where the strip's small letters couldn't be read.
    var todayInWords: String {
        if let urgent { return urgent }
        return joined(todaysNews, nextTurnInWords)
    }

    /// The same, for VoiceOver.
    var todaySpoken: String { joined(todaysNews, spokenCountdown) }

    private var nextTurnInWords: String {
        let turn = nextTurn
        let name = turn.session.rawValue
        if turn.kind == .closes { return "\(name) closes \(clock.dayAndTime(turn.at))." }
        if turn.at <= now + 2 * Self.hour { return "\(name) opens in \(clock.wait(until: turn.at))." }
        return "\(name) opens \(clock.dayAndTime(turn.at))."
    }

    /// One short line for the Today page that doesn't have the strip yet. At most one thing at a time:
    /// news that's close, then a session about to open, then news later on, then where the day is.
    var line: String {
        if let urgent { return urgent }
        let opening = nextOpening
        let name = opening.session.rawValue
        if opening.at <= now + 2 * Self.hour { return "\(name) opens in \(clock.wait(until: opening.at))." }
        if let bigNewsAhead { return bigNewsAhead }
        for session in Session.allCases.reversed() {
            guard let hours = session.openHours(at: now) else { continue }
            return "\(session.rawValue) is open until \(clock.time(hours.closes))."
        }
        return "\(name) opens \(clock.dayAndTime(opening.at))."
    }

    private func joined(_ news: String?, _ sessions: String) -> String {
        guard let news else { return sessions }
        return "\(news) \(sessions)"
    }
}

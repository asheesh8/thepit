import Foundation

/// What the check-ins say once there are enough of them. It counts, and never says why.
struct Pattern: Equatable, Identifiable {
    var id: String
    /// "On short sleep"
    var when: String
    var broke: Int, days: Int
    var otherwise: String
    var otherBroke: Int, otherDays: Int

    var gap: Double { Double(broke) / Double(days) - Double(otherBroke) / Double(otherDays) }

    static let checkInsNeeded = 10
    /// Fewer days than this on either side is a coincidence, not a pattern.
    static let daysNeeded = 5

    /// Days with both a signed check-in and a closing.
    static func days(_ checkIns: [CheckIn], _ closings: [Closing]) -> [(CheckIn, Closing)] {
        let closed = Dictionary(closings.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        return checkIns.compactMap { checkIn in closed[checkIn.day].map { (checkIn, $0) } }
    }

    static func find(_ checkIns: [CheckIn], _ closings: [Closing]) -> [Pattern] {
        let days = days(checkIns, closings)
        guard days.count >= checkInsNeeded else { return [] }
        func compare(_ id: String, _ when: String, _ otherwise: String, _ matches: (CheckIn) -> Bool) -> Pattern? {
            let yes = days.filter { matches($0.0) }
            let no = days.filter { !matches($0.0) }
            guard yes.count >= daysNeeded, no.count >= daysNeeded else { return nil }
            return Pattern(
                id: id,
                when: when,
                broke: yes.filter { !$0.1.keptLimits }.count,
                days: yes.count,
                otherwise: otherwise,
                otherBroke: no.filter { !$0.1.keptLimits }.count,
                otherDays: no.count
            )
        }
        return [
            compare("sleep", "On under six hours of sleep,", "On six or more,") {
                $0.sleep == .under5 || $0.sleep == .fiveToSix
            },
            compare("argument", "After an argument I hadn’t fixed,", "On other days,") { $0.argument == .notRight },
            compare("loss", "When I wanted to make back a loss,", "On other days,") { $0.push == .loss },
            compare("money", "When I needed the money,", "On other days,") { $0.push == .money },
            compare("heat", "When I was angry or anxious,", "On other days,") {
                $0.mood == .angry || $0.mood == .anxious
            },
            compare("body", "Drinking, smoking or sick,", "On other days,") { $0.body != nil && $0.body != .fine },
        ]
        .compactMap { $0 }
        .filter { $0.gap >= 0.2 }
        .sorted { $0.gap > $1.gap }
    }

    /// What is still missing before sleep can be compared, once there are enough days.
    static func missing(_ checkIns: [CheckIn], _ closings: [Closing]) -> String? {
        let days = days(checkIns, closings)
        let short = days.filter { $0.0.sleep == .under5 || $0.0.sleep == .fiveToSix }.count
        let long = days.count - short
        if short < daysNeeded { return "\((daysNeeded - short).of("more short night")) and I can compare sleep." }
        if long < daysNeeded { return "\((daysNeeded - long).of("more full night")) and I can compare sleep." }
        return nil
    }

    struct Mistake: Hashable {
        var tag: Trade.Tag
        var lost: Int, all: Int, otherLost: Int, otherAll: Int
    }

    /// Trades with one reason against every other trade. Both sides need five different days.
    static func mistakes(_ trades: [Trade]) -> [Mistake] {
        Trade.Tag.allCases.compactMap { tag in
            let some = trades.filter { $0.tag == tag }
            let others = trades.filter { $0.tag != tag }
            guard Set(some.map(\.day)).count >= daysNeeded, Set(others.map(\.day)).count >= daysNeeded else {
                return nil
            }
            return Mistake(
                tag: tag,
                lost: some.filter(\.lost).count,
                all: some.count,
                otherLost: others.filter(\.lost).count,
                otherAll: others.count
            )
        }
    }

    /// Trades off plan after 10:30 in New York, against the ones before it.
    static func late(_ trades: [Trade]) -> (off: Int, all: Int, earlyOff: Int, earlyAll: Int)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func isLate(_ trade: Trade) -> Bool {
            let parts = calendar.dateComponents([.hour, .minute], from: trade.at)
            return (10 * 60 + 30..<17 * 60).contains(parts.hour! * 60 + parts.minute!)
        }
        let late = trades.filter(isLate)
        let early = trades.filter { !isLate($0) }
        guard late.count >= daysNeeded, early.count >= daysNeeded else { return nil }
        let a = late.filter { !$0.inPlan }.count
        let b = early.filter { !$0.inPlan }.count
        guard Double(a) / Double(late.count) - Double(b) / Double(early.count) >= 0.2 else { return nil }
        return (a, late.count, b, early.count)
    }

    /// Trading days in a row with both the check-in and the closing done. Today counts once it is closed.
    static func streak(_ checkIns: [CheckIn], _ closings: [Closing], today: TradingDay) -> Int {
        let done = Set(days(checkIns, closings).map(\.0.day))
        var day = done.contains(today) ? today : today.previous
        var count = 0
        while done.contains(day) {
            count += 1
            day = day.previous
        }
        return count
    }
}

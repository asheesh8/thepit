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
    static let daysNeeded = 3

    /// Days with both a signed check-in and a closing.
    static func days(_ checkIns: [CheckIn], _ closings: [Closing]) -> [(CheckIn, Closing)] {
        let closed = Dictionary(closings.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        return checkIns.compactMap { checkIn in closed[checkIn.day].map { (checkIn, $0) } }
    }

    static func find(_ checkIns: [CheckIn], _ closings: [Closing]) -> [Pattern] {
        let days = days(checkIns, closings)
        guard days.count >= checkInsNeeded else { return [] }
        func compare(_ id: String, _ when: String, _ otherwise: String, _ matches: (CheckIn) -> Bool) -> Pattern? {
            let yes = days.filter { matches($0.0) }, no = days.filter { !matches($0.0) }
            guard yes.count >= daysNeeded, no.count >= daysNeeded else { return nil }
            return Pattern(id: id, when: when, broke: yes.filter { !$0.1.keptLimits }.count, days: yes.count,
                           otherwise: otherwise, otherBroke: no.filter { !$0.1.keptLimits }.count, otherDays: no.count)
        }
        return [
            compare("sleep", "On under six hours of sleep,", "On six or more,") { $0.sleep == .under5 || $0.sleep == .fiveToSix },
            compare("argument", "After an argument I hadn’t fixed,", "On other days,") { $0.argument == .notRight },
            compare("loss", "When I wanted to make back a loss,", "On other days,") { $0.push == .loss },
            compare("money", "When I needed the money,", "On other days,") { $0.push == .money },
            compare("heat", "When I was angry or anxious,", "On other days,") { $0.mood == .angry || $0.mood == .anxious },
            compare("body", "Drinking, smoking or sick,", "On other days,") { $0.body == .off },
        ]
        .compactMap { $0 }
        .filter { $0.gap >= 0.2 }
        .sorted { $0.gap > $1.gap }
    }

    /// Trading days in a row with both the check-in and the closing done. Today counts once it is closed.
    static func streak(_ checkIns: [CheckIn], _ closings: [Closing], today: TradingDay) -> Int {
        let done = Set(days(checkIns, closings).map(\.0.day))
        var day = done.contains(today) ? today : today.previous, count = 0
        while done.contains(day) { count += 1; day = day.previous }
        return count
    }
}

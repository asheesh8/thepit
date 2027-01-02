import Foundation

/// A US number or Fed event that can move the market, at the minute it comes out.
struct Release: Equatable {
    enum Kind: CaseIterable {
        case jobs, cpi, fed, fedTalk, pce, ppi, retail, gdp, openings, durable

        /// Starts a sentence as it is.
        var name: String {
            switch self {
            case .jobs: "The jobs report"
            case .cpi: "CPI"
            case .fed: "The Fed decision"
            case .fedTalk: "The Fed’s news conference"
            case .pce: "PCE inflation"
            case .ppi: "PPI"
            case .retail: "Retail sales"
            case .gdp: "GDP"
            case .openings: "Job openings"
            case .durable: "Durable goods"
            }
        }

        var midSentence: String { name.hasPrefix("The ") ? "the " + name.dropFirst(4) : name }

        var meaning: String {
            switch self {
            case .jobs: "How many people found work last month."
            case .cpi: "How fast prices are rising for shoppers."
            case .fed: "Where the Fed sets interest rates."
            case .fedTalk: "The Fed’s chair takes questions."
            case .pce: "The inflation number the Fed watches."
            case .ppi: "How fast prices are rising for businesses."
            case .retail: "How much shoppers spent."
            case .gdp: "How fast the economy is growing."
            case .openings: "How many jobs are waiting to be filled."
            case .durable: "Orders for things built to last."
            }
        }

        /// Only these are worth a warning. The rest are on the news page for whoever looks.
        var isBig: Bool { [.jobs, .cpi, .fed, .fedTalk, .pce].contains(self) }

        /// New York time.
        fileprivate var time: (hour: Int, minute: Int) {
            switch self {
            case .fed: (14, 0)
            case .fedTalk: (14, 30)
            case .openings: (10, 0)
            default: (8, 30)
            }
        }
    }

    let kind: Kind
    let at: Date
}

/// Dates published by the Bureau of Labor Statistics, the Bureau of Economic Analysis, the Census Bureau and the
/// Federal Reserve, whose sites say they are in the public domain. They are copied here, so nothing is downloaded.
/// The offices do move dates now and then. To refresh: bls.gov/schedule, bea.gov/news/schedule,
/// census.gov/economic-indicators, federalreserve.gov/monetarypolicy/fomccalendars.htm.
/// Last checked January 1, 2027. The news page shows that date, so change it there too.
enum Releases {
    /// The last day these lists cover. After it the app says it doesn't know, and never that a day is quiet.
    private static let lastDay = (year: 2027, month: 12, day: 22)

    /// Month and day in 2027.
    private static let dates: [(Release.Kind, String)] = [
        (.jobs, "1/8 2/5 3/5 4/2 5/7 6/4 7/2 8/6 9/3 10/8 11/5 12/3"),
        (.cpi, "1/13 2/11 3/10 4/13 5/12 6/10 7/14 8/11 9/14 10/14 11/10 12/10"),
        // The October 26-27 meeting is about strategy, with no rate decision.
        (.fed, "1/27 3/17 4/28 6/9 7/28 9/15 11/17"),
        (.fedTalk, "1/27 3/17 4/28 6/9 7/28 9/15 11/17"),
        (.pce, "1/28 2/25 3/31 4/29 5/27 6/25 7/29 8/25 9/30 10/28 11/24 12/22"),
        (.gdp, "1/28 2/25 3/31 4/29 5/27 6/25 7/29 8/25 9/30 10/28 11/24 12/22"),
        (.ppi, "1/14 2/12 3/12 4/14 5/13 6/11 7/15 8/10 9/10 10/15 11/12 12/15"),
        (.retail, "1/15 2/17 3/16 4/16 5/14 6/16 7/16 8/16 9/16 10/15 11/16 12/15"),
        (.openings, "1/5 2/2 3/9 3/30 5/4 6/2 6/29 8/3 8/31 10/5 11/2 12/1"),
        (.durable, "1/27 2/25 3/25 4/27 5/27 6/25 7/28 8/25 9/27 10/27 11/24 12/22"),
    ]

    private static let newYork: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    /// In time order. Of two at the same minute, the bigger comes first, which is the order of the table above.
    static let all: [Release] =
        dates
        .flatMap { kind, days in
            days.split(separator: " ").map { Release(kind: kind, at: date(String($0), at: kind.time)) }
        }
        .enumerated()
        .sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
        .map(\.element)

    /// Reads one entry of the table, such as "1/13". A typing mistake there stops the tests, never a trader's phone:
    /// the table is part of the app, and the tests read all of it.
    private static func date(_ monthAndDay: String, at time: (hour: Int, minute: Int)) -> Date {
        let parts = monthAndDay.split(separator: "/").compactMap { Int($0) }
        let components = DateComponents(
            year: lastDay.year,
            month: parts[0],
            day: parts[1],
            hour: time.hour,
            minute: time.minute
        )
        return newYork.date(from: components)!
    }

    static func on(_ day: TradingDay) -> [Release] {
        all.filter { TradingDay($0.at) == day }
    }

    /// Whether the lists cover this day.
    static func knows(_ day: TradingDay) -> Bool {
        guard day.year == lastDay.year else { return false }
        return (day.month, day.day) <= (lastDay.month, lastDay.day)
    }

    /// The next big one still to come in this futures day.
    static func nextBig(on day: TradingDay, now: Date) -> Release? {
        on(day).first { $0.kind.isBig && $0.at > now }
    }

    /// Every big release of the next day that has one, such as the Fed's decision and its news conference.
    /// Empty when the lists don't cover `day`, because then something nearer could be missing.
    static func nextBigDay(after day: TradingDay, now: Date) -> [Release] {
        let next = all.first { $0.kind.isBig && $0.at > now && TradingDay($0.at) != day }
        guard knows(day), let next else { return [] }
        return on(TradingDay(next.at)).filter(\.kind.isBig)
    }
}

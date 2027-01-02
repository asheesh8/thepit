import Foundation

/// How a firm's limit moves as the balance grows.
enum LimitRule: String, Codable, CaseIterable {
    case highestClose, highestBalance, fixed, unknown

    var label: String {
        switch self {
        case .highestClose: "follows my highest close"
        case .highestBalance: "follows my highest balance"
        case .fixed: "never moves"
        case .unknown: "I don’t know"
        }
    }
    var follows: Bool { self == .highestClose || self == .highestBalance }
}

/// A prop account, and the sums that say how many dollars are left before it fails.
///
/// The limit sits `maxLoss` under `mark`. For accounts that trail, `mark` is the highest close, or the highest
/// balance including open profit. For accounts that never move, it is the starting balance. `lock` is where the
/// limit stops rising. When the rule is unknown there is no limit and no room, only what the trader typed today.
struct PropAccount: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var start: Int
    var maxLoss: Int
    var rule: LimitRule
    var lock: Int?
    var target: Int?
    var dailyLoss: Int?
    /// Where the limit goes after a payout, for firms that reset it.
    var lineAfterPayout: Int?
    /// When the firm's rules were read, if they were filled in from the firm's own pages.
    var rulesChecked: String?

    private(set) var balance: Int
    private(set) var mark: Int
    /// The trading day the balance belongs to, and when it was typed.
    private(set) var day: TradingDay
    private(set) var typedAt: Date
    /// Dollars left as typed by the trader, for accounts with no known rule.
    private(set) var told: Int?
    /// A logged trade took it to its limit. Winning some back doesn't undo that; only the firm's own number does.
    private(set) var reached: Bool?
    /// How much further today's typed balance fell than the log explains, as zero or less.
    private(set) var unlogged: Int?

    init(
        name: String,
        start: Int,
        maxLoss: Int,
        rule: LimitRule,
        lock: Int? = nil,
        target: Int? = nil,
        dailyLoss: Int? = nil,
        lineAfterPayout: Int? = nil,
        rulesChecked: String? = nil,
        balance: Int? = nil,
        highest: Int? = nil,
        now: Date = Clock.now
    ) {
        self.name = name
        self.start = start
        self.maxLoss = maxLoss
        self.rule = rule
        self.lock = lock
        self.target = target
        self.dailyLoss = dailyLoss
        self.lineAfterPayout = lineAfterPayout
        self.rulesChecked = rulesChecked
        self.balance = balance ?? start
        mark = rule.follows ? max(start, highest ?? start) : start
        if rule == .highestBalance { mark = max(mark, self.balance) }
        day = TradingDay(now)
        typedAt = now
    }

    /// An account known only by the room the trader typed in the check-in.
    init(name: String, told: Int, now: Date = Clock.now) {
        self.init(name: name, start: 0, maxLoss: 0, rule: .unknown, now: now)
        self.told = told
    }

    // MARK: The sums

    /// The balance that fails the account.
    var limit: Int? {
        rule == .unknown ? nil : min(mark - maxLoss, lock ?? .max)
    }

    var isLocked: Bool { lock.map { rule.follows && mark - maxLoss >= $0 } ?? false }

    /// Dollars left before the account fails. Nil means the app cannot say.
    func room(on today: TradingDay) -> Int? {
        if let limit { return max(0, balance - limit) }
        return day == today ? told.map { max(0, $0) } : nil
    }

    var failed: Bool { reached == true || atLimit }

    private var atLimit: Bool { limit.map { balance <= $0 } ?? told.map { $0 <= 0 } ?? false }

    /// How much of the allowed loss is gone, from 0 to 1. Unknown counts as all of it, so it never looks safe.
    func used(on today: TradingDay) -> Double {
        guard let room = room(on: today), maxLoss > 0 else { return 1 }
        return min(1, max(0, 1 - Double(room) / Double(maxLoss)))
    }

    /// Nil when nobody has said where the account started.
    var toTarget: Int? {
        if start == 0, mark > maxLoss { return nil }
        return target.map { max(0, start + $0 - balance) }
    }

    // MARK: What happens to it

    /// A new trading day began. Yesterday's last balance was its close, so the limit may have risen.
    mutating func roll(to today: TradingDay) {
        guard day < today else { return }
        if rule == .highestClose { mark = max(mark, balance) }
        day = today
        told = nil
        unlogged = nil
        if rule == .unknown { reached = nil }
    }

    mutating func traded(_ result: Int) {
        balance += result
        if let told { self.told = told + result }
        if rule == .highestBalance { mark = max(mark, balance) }
        if atLimit { reached = true }
    }

    /// A trade given to this account after the fact. Yesterday's win was in yesterday's close, so the limit rose too.
    mutating func traded(_ result: Int, on tradingDay: TradingDay) {
        traded(result)
        if tradingDay < day, rule == .highestClose { mark = max(mark, balance) }
    }

    /// A trade that was logged by mistake. `dip` is how far below today's balance the other trades went, as zero or
    /// less.
    mutating func undo(_ result: Int, dip: Int) {
        reached = nil
        traded(-result)
        if limit.map({ balance + dip <= $0 }) ?? told.map({ $0 + dip <= 0 }) ?? false { reached = true }
    }

    /// The trader typed what the firm shows, in the middle of a session or after the close.
    /// `counts` when the morning's balance was already known, so a drop has to be from today.
    mutating func type(balance new: Int, closed: Bool, counts: Bool = false, now: Date = Clock.now) {
        if counts, rule != .unknown { unlogged = min(0, (unlogged ?? 0) + new - balance) }
        balance = new
        reached = nil
        typedAt = now
        day = TradingDay(now)
        if closed, rule == .highestClose { mark = max(mark, new) }
        if rule == .highestBalance { mark = max(mark, new) }
    }

    mutating func type(highest new: Int) { if rule.follows { mark = max(start, new) } }

    /// The trader typed the dollars left, which says the balance was off.
    mutating func type(room new: Int, now: Date = Clock.now) {
        reached = nil
        typedAt = now
        day = TradingDay(now)
        if let limit { balance = limit + new } else { told = new }
    }

    /// The firm's page shows a different failing balance, and the firm is right.
    mutating func type(limit new: Int) {
        reached = nil
        mark = new + maxLoss
        if let lock, new > lock { self.lock = new }
    }

    mutating func paidOut(_ amount: Int) {
        balance -= amount
        if let lineAfterPayout { type(limit: lineAfterPayout) }
    }

    mutating func setRule(_ new: LimitRule, maxLoss: Int, lock: Int?, highest: Int?) {
        reached = nil
        // Without a known start, the line stays where it is.
        let line = start == 0 && mark > 0 ? mark : start
        rule = new
        self.maxLoss = maxLoss
        self.lock = new.follows ? lock : nil
        mark = new.follows ? max(start, highest ?? start) : line
        if new != .unknown { told = nil }
    }
}

/// Accounts whose rules were read on the firms' own help pages on January 1, 2027.
struct Plan: Identifiable, Equatable {
    var firm: String
    var name: String
    var start: Int
    var maxLoss: Int
    var rule: LimitRule
    var lock: Int?
    var target: Int?
    var dailyLoss: Int?
    var lineAfterPayout: Int?
    /// Said out loud when the firm's rule has a catch the sums leave out.
    var note: String?
    var id: String { firm + name }

    static let checked = "January 1, 2027"
    static let firms = ["Topstep", "Apex"]

    static let all: [Plan] = {
        var plans: [Plan] = []
        for (size, loss) in [(50, 2_000), (100, 3_000), (150, 4_500)] {
            plans.append(
                Plan(
                    firm: "Topstep",
                    name: "\(size)K Combine",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestClose,
                    lock: size * 1000,
                    target: size * 60
                )
            )
        }
        for (size, loss) in [(50, 2_000), (100, 3_000), (150, 4_500)] {
            plans.append(
                Plan(
                    firm: "Topstep",
                    name: "\(size)K Express Funded",
                    start: 0,
                    maxLoss: loss,
                    rule: .highestClose,
                    lock: 0,
                    lineAfterPayout: 0
                )
            )
        }
        let tradovate =
            "On Rithmic and WealthCharts the limit stops rising at the target. On Tradovate it never stops, so I keep it rising."
        for (size, loss, target, daily) in [
            (25, 1_000, 1_500, 500), (50, 2_000, 3_000, 1_000), (100, 3_000, 6_000, 1_500), (150, 4_000, 9_000, 2_000),
        ] {
            plans.append(
                Plan(
                    firm: "Apex",
                    name: "\(size)K end of day",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestClose,
                    target: target,
                    dailyLoss: daily,
                    note: tradovate
                )
            )
        }
        for (size, loss, target) in [(25, 1_000, 1_500), (50, 2_000, 3_000), (100, 3_000, 6_000), (150, 4_000, 9_000)] {
            plans.append(
                Plan(
                    firm: "Apex",
                    name: "\(size)K intraday",
                    start: size * 1000,
                    maxLoss: loss,
                    rule: .highestBalance,
                    target: target,
                    note: tradovate
                )
            )
        }
        return plans
    }()

    func account(balance: Int, highest: Int?) -> PropAccount {
        PropAccount(
            name: "\(firm) \(name)",
            start: start,
            maxLoss: maxLoss,
            rule: rule,
            lock: lock,
            target: target,
            dailyLoss: dailyLoss,
            lineAfterPayout: lineAfterPayout,
            rulesChecked: Self.checked,
            balance: balance,
            highest: highest
        )
    }
}

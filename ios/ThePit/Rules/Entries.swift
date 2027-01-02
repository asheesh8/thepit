import Foundation

struct Trade: Codable, Identifiable, Equatable {
    enum Side: String, Codable, CaseIterable { case short, long }

    enum Tag: String, Codable, CaseIterable {
        case chased, gettingBack, tooBig, movedStop, bored, missingIt
        var label: String {
            switch self {
            case .chased: "chased it"
            case .gettingBack: "was getting it back"
            case .tooBig: "went too big"
            case .movedStop: "moved my stop"
            case .bored: "was bored"
            case .missingIt: "was scared of missing it"
            }
        }
    }

    enum Want: String, Codable, CaseIterable {
        case nextSetup, moneyBack
        var label: String { self == .nextSetup ? "my next setup" : "my money back" }
    }

    /// How a planned trade was handled once it was on.
    enum Handled: String, Codable, CaseIterable {
        case leftAlone, tookEarly, movedStop, closedScared
        var label: String {
            switch self {
            case .leftAlone: "left it alone"
            case .tookEarly: "took profit early"
            case .movedStop: "moved my stop"
            case .closedScared: "closed it scared"
            }
        }
    }

    static let markets = ["MNQ", "NQ", "MES", "ES", "MGC"]

    var id = UUID()
    var at = Clock.now
    var day = TradingDay()
    var result = 0
    var side = Side.long
    var market = ""
    var account: UUID?
    var inPlan = true
    var tag: Tag?
    var handled: Handled?
    var want: Want?
    var note = ""
    /// A chart picture is kept next to the ledger, named after the trade.
    var hasChart: Bool?
    /// The strategy it was a trade of.
    var strategy: UUID?
    /// Prices and risk, only if I went back to add them.
    var details: TradeDetails?

    var lost: Bool { result < 0 }
}

extension [Trade] {
    var net: Int { reduce(0) { $0 + $1.result } }
    /// The most these trades were down, in order, as zero or less.
    var low: Int {
        var net = 0
        var low = 0
        for trade in self {
            net += trade.result
            low = Swift.min(low, net)
        }
        return low
    }
}

/// The questions at the end of the day.
struct Closing: Codable, Equatable {
    enum Kept: String, Codable, CaseIterable {
        case kept, pastLoss, tooMany, sizedUp, movedStop
        var label: String {
            switch self {
            case .kept: "kept my limits"
            case .pastLoss: "went past my loss"
            case .tooMany: "took too many trades"
            case .sizedUp: "sized up"
            case .movedStop: "moved my stop"
            }
        }
    }

    enum Hit: String, Codable, CaseIterable {
        case no, little, hard, veryHard
        var label: String {
            switch self {
            case .no: "not at all"
            case .little: "a little"
            case .hard: "hard"
            case .veryHard: "very hard"
            }
        }
    }

    /// How last session's note to yourself went.
    enum Goal: String, Codable, CaseIterable {
        case did, mostly, didNot
        var label: String {
            switch self {
            case .did: "did it"
            case .mostly: "mostly did it"
            case .didNot: "didn’t do it"
            }
        }
    }

    /// What the setup did on a day with no trade.
    enum Waited: String, Codable, CaseIterable {
        case came, never, without
        var label: String {
            switch self {
            case .came: "came, and I sat out"
            case .never: "never came"
            case .without: "went without me"
            }
        }
    }

    var day: TradingDay
    var traded: Bool
    var goalNote: String?
    var goal: Goal?
    var waited: Waited?
    var kept: Kept?
    var hit: Hit?
    var note = ""
    var signedAt: Date?

    /// The stop signed that morning, and how many trades there were at the close.
    var stop: CheckIn.Stop?
    var count: Int?
    /// What the log says was broken, whatever the answer was.
    var logged: Kept?

    var outcome: Kept? { kept == .kept ? logged ?? .kept : kept }

    /// A day with no trade is a day the limits were kept.
    var keptLimits: Bool { !traded || outcome == .kept }

    /// Follows "I traded twice and".
    var result: [Phrase] {
        guard let kept, let outcome else { return [] }
        if kept == outcome { return [.mine(kept.label + ".")] }
        return [.app("said I"), .mine(kept.label + ","), .app("but"), .mine(outcome.label + ".")]
    }

    /// Going a little past the stop on the last trade is slippage. Trading again after it, or far past it, is not.
    static func broken(_ trades: [Trade], stop: CheckIn.Stop?) -> Kept? {
        guard let stop, !trades.isEmpty else { return nil }
        if stop.trades == 0 { return .tooMany }
        var net = 0
        for trade in trades {
            net += trade.result
            if -net * 10 > stop.loss * 11 { return .pastLoss }
            if net <= -stop.loss, trade != trades.last { return .pastLoss }
        }
        return trades.count > stop.trades ? .tooMany : nil
    }
}

struct Money: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case fee, payout }
    var id = UUID()
    var kind: Kind
    var amount: Int
    var account = ""
    var day = TradingDay()
}

struct WeekNote: Codable, Equatable {
    /// The week's Monday.
    var week: TradingDay
    var broke: Closing.Kept?
    var change: String
}

/// The trader's own promise, being kept.
struct Hold: Codable, Equatable {
    enum Reason: String, Codable { case twoLosses, moneyBack }
    var day: TradingDay
    var promise: CheckIn.Promise
    var reason: Reason
    /// They signed this promise today. Without a check-in the app offers the walk.
    var signed: Bool
    var until: Date
}

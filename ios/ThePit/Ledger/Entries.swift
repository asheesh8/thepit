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
    var want: Want?
    var note = ""

    var lost: Bool { result < 0 }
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

    var day: TradingDay
    var traded: Bool
    var kept: Kept?
    var hit: Hit?
    var note = ""
    var signedAt: Date?

    /// A day with no trade is a day the limits were kept.
    var keptLimits: Bool { !traded || kept == .kept }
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

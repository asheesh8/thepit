import Foundation

/// One trader's check-in for one trading day. Every answer starts empty.
struct CheckIn: Codable, Equatable {
    enum Sleep: String, Codable, CaseIterable {
        case under5, fiveToSix, sixToSeven, sevenPlus
        var label: String {
            switch self {
            case .under5: "under 5 hours"
            case .fiveToSix: "5 to 6 hours"
            case .sixToSeven: "6 to 7 hours"
            case .sevenPlus: "7 hours or more"
            }
        }
    }

    enum Mood: String, Codable, CaseIterable {
        case calm, sharp, tired, anxious, angry, hyped
    }

    enum Push: String, Codable, CaseIterable {
        case nothing, loss, money, bored, missingOut
        var label: String {
            switch self {
            case .nothing: "Nothing is pushing me"
            case .loss: "I want to make back a loss"
            case .money: "I need the money"
            case .bored: "I’m bored"
            case .missingOut: "I’m scared of missing out"
            }
        }
    }

    enum Argument: String, Codable, CaseIterable {
        case no, madeRight, notRight
        var label: String {
            switch self {
            case .no: "No"
            case .madeRight: "Yes, and we made it right"
            case .notRight: "Yes, and it’s not right yet"
            }
        }
    }

    enum Body: String, Codable, CaseIterable {
        case fine, drinking, high, sick
        var label: String {
            switch self {
            case .fine: "sober and well"
            case .drinking: "hungover or drinking"
            case .high: "high"
            case .sick: "sick"
            }
        }
    }

    struct Stop: Codable, Equatable {
        var loss: Int
        var trades: Int
        var label: String { "\(loss.dollars) or \(trades) \(trades == 1 ? "trade" : "trades")" }
    }

    enum Setup: String, Codable, CaseIterable {
        /// `own` is one of the trader's strategies, named in the check-in's `own`.
        case sweep, failedGap, fourHourGap, openingRange, failedBreakout, own, none
        static let builtIn: [Setup] = [.sweep, .failedGap, .fourHourGap, .openingRange, .failedBreakout]
        var label: String {
            switch self {
            case .sweep: "a liquidity sweep"
            case .failedGap: "a fair value gap that fails"
            case .fourHourGap: "a 4-hour gap"
            case .openingRange: "an opening range break"
            case .failedBreakout: "a failed breakout"
            case .own: "my own setup"
            case .none: "nothing, no trade today"
            }
        }
        /// The setups that happen at a session high or low.
        var needsLevel: Bool { self == .sweep || self == .failedBreakout }
        var levelPrefix: String { self == .sweep ? "a sweep of" : "a failed breakout at" }
    }

    /// A strategy as it was called that morning, so an old day reads the same after it is renamed or removed.
    struct Own: Codable, Equatable, Hashable {
        var id: UUID
        var name: String
    }

    enum Level: String, Codable, CaseIterable {
        case asiaHigh, asiaLow, londonHigh, londonLow, newYorkHigh, newYorkLow
        var label: String {
            switch self {
            case .asiaHigh: "Asia high"
            case .asiaLow: "Asia low"
            case .londonHigh: "London high"
            case .londonLow: "London low"
            case .newYorkHigh: "New York high"
            case .newYorkLow: "New York low"
            }
        }
    }

    enum Promise: String, Codable, CaseIterable {
        case walkAway, stopForDay, oneMicro
        var words: String {
            switch self {
            case .walkAway: "walk away for 15 minutes"
            case .stopForDay: "stop for the day"
            case .oneMicro: "drop to one micro"
            }
        }
        var label: String { "I " + words }
    }

    /// How long "walk away" lasts.
    static let walkMinutes = 15

    var day: TradingDay
    var sleep: Sleep?
    var mood: Mood?
    var push: Push?
    var argument: Argument?
    /// The trader has read "Make it right before you trade" and chosen to keep going.
    var keptGoing = false
    /// The same, after the reply to wanting to make back a loss. Missing from check-ins saved before it existed.
    var keptGoingAfterLoss: Bool?
    var body: Body?
    /// They read "Sit this one out" and chose to trade anyway.
    var keptGoingAfterBody: Bool?
    /// The habit they chose to be asked about, if any.
    var habit: Habit?
    var habitAnswer: Habit.Answer?
    var account: Account?
    var stop: Stop?
    var setup: Setup?
    /// Missing from check-ins saved before strategies existed.
    var own: Own?
    var level: Level?
    var entryMinutes = 5
    var promise: Promise?
    var signedAt: Date?

    enum Step: String, Codable, CaseIterable {
        case sleep, mood, push, argument, body, habit, setup, level, room, stop, promise

        var name: String {
            switch self {
            case .sleep: "Sleep"
            case .mood: "State"
            case .push: "What’s pushing me"
            case .argument: "Argument"
            case .body: "Sober and well"
            case .habit: "Habit"
            case .room: "Room left"
            case .stop: "My stop"
            case .setup: "Setup"
            case .level: "Level"
            case .promise: "After two losses"
            }
        }
    }

    /// The setup in words, without its level.
    var setupName: String? { setup == .own ? own?.name ?? setup?.label : setup?.label }

    /// "a sweep of Asia high", "a 4-hour gap"
    var waitingFor: String? {
        guard let setup, setup != .none else { return nil }
        return setup.needsLevel ? "\(setup.levelPrefix) \(level?.label ?? "a level")" : setupName
    }

    var notTrading: Bool { setup == CheckIn.Setup.none }

    /// Questions that apply, given the answers so far. The setup comes before the money, so a day with
    /// no trade ends there.
    var steps: [Step] {
        Step.allCases.filter {
            switch $0 {
            case .habit: habit != nil
            case .level: setup?.needsLevel ?? false
            case .room, .stop: !notTrading
            // With one trade allowed there is no losing two in a row.
            case .promise: !notTrading && stop?.trades != 1
            default: true
            }
        }
    }

    func isAnswered(_ step: Step) -> Bool {
        switch step {
        case .sleep: sleep != nil
        case .mood: mood != nil
        case .push: push != nil && !needsReply(.push)
        case .argument: argument != nil && !needsReply(.argument)
        case .body: body != nil && !needsReply(.body)
        case .habit: habitAnswer != nil
        case .room: account != nil
        case .stop: stop != nil
        case .setup: setup != nil
        case .level: level != nil
        case .promise: promise != nil
        }
    }

    /// The app has something to say about this answer, and the trader hasn't chosen to keep going yet.
    func needsReply(_ step: Step) -> Bool {
        switch step {
        case .push: push == .loss && keptGoingAfterLoss != true
        case .argument: argument == .notRight && !keptGoing
        case .body: body != nil && body != .fine && keptGoingAfterBody != true
        default: false
        }
    }

    var nextStep: Step? { steps.first { !isAnswered($0) } }

    mutating func answer(push value: Push) {
        push = value
        keptGoingAfterLoss = nil
    }

    mutating func answer(argument value: Argument) {
        argument = value
        keptGoing = false
    }

    mutating func answer(body value: Body) {
        body = value
        keptGoingAfterBody = nil
    }

    /// They read "Sit this one out" and agreed.
    mutating func sitOut() {
        keptGoingAfterBody = true
        answer(setup: .none)
    }

    /// Changing the account can leave less room than the stop allows, so the stop is asked again.
    mutating func answer(account value: Account) {
        account = value
        if let stop, stop.loss > value.room { self.stop = nil }
    }

    mutating func answer(setup value: Setup) {
        if value != setup { level = nil }
        setup = value
        own = nil
    }

    mutating func answer(own value: Own) {
        answer(setup: .own)
        own = value
    }
}

struct Account: Codable, Equatable, Hashable {
    var name: String
    /// Dollars left before the account fails.
    var room: Int
}

extension Int {
    var dollars: String { "$" + formatted(.number.locale(Locale(identifier: "en_US"))) }
}

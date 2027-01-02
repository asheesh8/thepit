import Foundation

/// One thing outside trading that a trader can choose to be asked about. Off unless they turn it on,
/// and never more than one, so the check-in stays short.
enum Habit: String, Codable, CaseIterable {
    case gym, walk, run

    enum Answer: String, Codable, CaseIterable {
        case done, later, notToday
    }

    var name: String {
        switch self {
        case .gym: "The gym"
        case .walk: "A walk"
        case .run: "A run"
        }
    }

    var question: String {
        switch self {
        case .gym: "Is the gym in your day?"
        case .walk: "Is a walk in your day?"
        case .run: "Is a run in your day?"
        }
    }

    func label(_ answer: Answer) -> String {
        switch answer {
        case .done: "I already went"
        case .later: "I’m going after"
        case .notToday: "Not today"
        }
    }

    private var place: String {
        switch self {
        case .gym: "to the gym"
        case .walk: "for a walk"
        case .run: "for a run"
        }
    }

    func words(_ answer: Answer) -> [Phrase] {
        switch answer {
        case .done: [.app("I already"), .answer("went \(place).", .habit)]
        case .later: [.app("I’m going \(place)"), .answer("after I trade.", .habit)]
        case .notToday: [.app("I’m"), .answer("not going \(place) today.", .habit)]
        }
    }
}

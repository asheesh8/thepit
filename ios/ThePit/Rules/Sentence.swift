import Foundation

/// A run of words in the check-in. Thin words are the app's, bold words are the trader's answers.
struct Phrase: Equatable {
    var text: String
    var answers: CheckIn.Step?
    var isBlank = false
    var startsParagraph = false
    /// Said in red, where "not in my plan" is the thing to notice.
    var warns = false

    static func app(_ text: String) -> Phrase { Phrase(text: text) }
    static func answer(_ text: String, _ step: CheckIn.Step) -> Phrase { Phrase(text: text, answers: step) }
    /// Bold words that aren't a check-in answer, so they can't be tapped to change one.
    static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) }
    /// My own doing, past a limit I set.
    static func past(_ text: String) -> Phrase { Phrase(text: text, answers: .setup, warns: true) }
    static let blank = Phrase(text: "", isBlank: true)
}

extension [Phrase] {
    /// Plain words, for VoiceOver and for storing.
    var spoken: String {
        map { $0.isBlank ? "blank" : $0.text }.joined(separator: " ").replacing("\u{A0}", with: " ")
    }
}

extension CheckIn {
    /// The sentence so far. `open` is the question being asked, shown as a blank.
    /// With `paragraphs` it reads as three: me, my plan, my limits.
    func sentence(open: Step? = nil, paragraphs: Bool = false) -> [Phrase] {
        steps.flatMap { step -> [Phrase] in
            if step == open { return prompt(for: step) + [.blank] }
            // The level is part of the setup's words, so an open level replaces them.
            if step == .setup, open == .level { return [] }
            guard isAnswered(step) || needsReply(step) else { return [] }
            var phrases = words(for: step)
            if paragraphs, step == .room || step == .setup, !phrases.isEmpty { phrases[0].startsParagraph = true }
            return phrases
        }
    }

    var plainText: String { sentence().spoken }

    private func prompt(for step: Step) -> [Phrase] {
        switch step {
        case .sleep: [.app("I slept")]
        case .mood, .body: [.app("I’m")]
        case .push, .argument, .habit, .room: []
        case .stop: [.app("I stop at")]
        case .setup: [.app("I’m waiting for")]
        case .level: [.app("I’m waiting for"), .answer(setup?.levelPrefix ?? "", .setup)]
        case .promise: [.app("If I lose two in a row,")]
        }
    }

    private func words(for step: Step) -> [Phrase] {
        switch step {
        case .sleep:
            return [.app("I slept"), .answer("\(sleep!.label.replacing(" to ", with: "\u{A0}to\u{A0}")).", step)]
        case .mood: return [.app("I’m"), .answer("\(mood!.rawValue).", step)]
        case .push:
            switch push! {
            case .nothing: return [.answer("Nothing", step), .app("is pushing me.")]
            case .loss: return [.app("I want to"), .answer("make back a loss.", step)]
            case .money: return [.app("I need"), .answer("the money.", step)]
            case .bored: return [.app("I’m"), .answer("bored.", step)]
            case .missingOut: return [.app("I’m"), .answer("scared of missing out.", step)]
            }
        case .argument:
            switch argument! {
            case .no: return [.app("I argued with"), .answer("no one.", step)]
            case .madeRight: return [.app("I argued with someone and"), .answer("made it right.", step)]
            case .notRight: return [.app("I argued with someone and"), .answer("it’s not right yet.", step)]
            }
        case .body: return [.app("I’m"), .answer("\(body!.label).", step)]
        case .habit: return habit!.words(habitAnswer!)
        case .room: return [.app("\(account!.name) has"), .answer("\(account!.room.dollars)\u{A0}left.", step)]
        case .stop:
            return [
                .app("I stop at"),
                .answer("\(stop!.label.replacing("\(stop!.trades) tr", with: "\(stop!.trades)\u{A0}tr")).", step),
            ]
        case .setup:
            let setup = setup!
            if setup == .none { return [.app("I’m"), .answer("not trading today.", step)] }
            if setup.needsLevel {
                return level == nil ? [] : [.app("I’m waiting for"), .answer(setup.levelPrefix, step)]
            }
            // A strategy has its own words for the entry.
            if setup == .own { return [.app("I’m waiting for"), .answer("\(setupName!).", step)] }
            return [.app("I’m waiting for"), .answer("\(setup.label),", step), .app("then a"), entry]
        case .level: return [.answer("\(level!.label),", step), .app("then a"), entry]
        case .promise:
            return [
                .app("If I lose two in a row, I"),
                .answer("\(promise!.words.replacing("15 ", with: "15\u{A0}")).", step),
            ]
        }
    }

    private var entry: Phrase { .answer("\(entryMinutes)-minute entry.", setup!.needsLevel ? .level : .setup) }
}

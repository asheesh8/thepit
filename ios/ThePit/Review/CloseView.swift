import SwiftUI

/// Closing the day, signed the same way as the morning.
struct CloseView: View {
    private enum Step { case goal, traded, waited, kept, hit, balance, note, sign }
    let day: TradingDay
    let count: Int
    @Environment(Pit.self) private var pit
    @Environment(Motion.self) private var motion: Motion?
    @State private var path: [Step]
    @State private var closing: Closing
    @State private var balance: Int?
    @State private var digits = ""
    @State private var fixing = false

    init(day: TradingDay, count: Int, goal: String?, written: String = "") {
        self.day = day
        self.count = count
        _path = State(initialValue: [goal != nil ? .goal : count > 0 ? .kept : .traded])
        _closing = State(
            initialValue: Closing(day: day, traded: count > 0, goalNote: goal, note: written, count: count)
        )
    }

    private var step: Step { path.last! }
    private var account: PropAccount? {
        let name = pit.checkIn(on: day)?.account?.name
        return pit.ledger.book.accounts.first { $0.name == name && $0.rule != .unknown && !$0.failed }
    }

    var body: some View {
        switch step {
        case .goal:
            ask(60) {
                Tray(question: "How did last session’s note go?") {
                    ForEach(Closing.Goal.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 44, height: 74) {
                            closing.goal = option
                            go(count > 0 ? .kept : .traded)
                        }
                    }
                }
            }
        case .waited:
            ask(66) {
                Tray(question: "What happened to your setup?") {
                    ForEach(Closing.Waited.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 38, height: 70) {
                            closing.waited = option
                            go(.note)
                        }
                    }
                }
            }
        case .traded:
            ask(100) {
                Tray(question: "Did you trade \(day == pit.day ? "today" : "on \(day.name)")?") {
                    Answer(label: "didn’t trade", size: 46, height: 84) {
                        closing.traded = false
                        closing.kept = nil
                        closing.logged = nil
                        closing.hit = nil
                        go(waitingFor == nil ? .note : .waited)
                    }
                    Answer(label: "traded, and didn’t log it", size: 33, height: 72) {
                        closing.traded = true
                        closing.waited = nil
                        go(.kept)
                    }
                }
            }
        case .kept:
            ask(84) {
                Tray(question: keptQuestion) {
                    ForEach(Closing.Kept.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 36, height: 60) {
                            closing.kept = option
                            closing.stop = limits
                            closing.logged = Closing.broken(pit.ledger.trades(on: day), stop: limits)
                            go(.hit)
                        }
                    }
                }
            }
        case .hit:
            ask(66) {
                Tray(question: "How hard did \(day == pit.day ? "today" : day.name) hit you?") {
                    ForEach(Closing.Hit.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 44, height: 70) {
                            closing.hit = option
                            go(account == nil ? .note : .balance)
                        }
                    }
                }
            }
        case .balance: if let account { balanceStep(account) }
        case .note:
            ask(50) {
                Tray(question: "One line to yourself for next session. You’ll see it before you check in.") {
                    Line(label: "Next time", text: $closing.note) { go(.sign) }
                    Main(label: closing.note.isEmpty ? "Nothing to add" : "That’s it", carries: false) { go(.sign) }
                        .padding(.top, 12)
                    if let goal = closing.goalNote, closing.note.isEmpty {
                        Plain(label: "Same as last time") {
                            closing.note = goal
                            go(.sign)
                        }.frame(maxWidth: .infinity)
                    } else {
                        Color.clear.frame(height: 12)
                    }
                }
            }
        case .sign:
            HoldPage(
                left: day.name,
                phrases: sentence,
                label: "Hold to close the day",
                back: back,
                cancel: cancel,
                done: save
            )
        }
    }

    private func ask<T: View>(_ largest: CGFloat, @ViewBuilder _ tray: () -> T) -> some View {
        Asking(
            left: day.name,
            back: path.count > 1 ? back : nil,
            cancel: cancel,
            phrases: sentence,
            largest: largest,
            answers: tray
        )
    }

    private func balanceStep(_ account: PropAccount) -> some View {
        ask(56) {
            if fixing {
                let typed = Int(digits)
                Tray {
                    Keypad(digits: $digits, minus: account.start == 0)
                    Main(label: typed.map { "It closed at \($0.balance)" } ?? "Where did it close?") {
                        balance = typed
                        fixing = false
                        go(.note)
                    }
                    .disabled(typed == nil).padding(.vertical, 8)
                }
            } else {
                Tray(question: "Is this where \(account.name) closed?") {
                    Huge(text: account.balance.balance, largest: 110).padding(.top, 10).padding(.bottom, 20)
                    Main(label: "Yes, \(account.balance.balance)") {
                        balance = account.balance
                        go(.note)
                    }
                    Plain(label: "No, fix it") {
                        digits = ""
                        fixing = true
                    }
                }
            }
        }
    }

    private var waitingFor: String? { pit.checkIn(on: day)?.waitingFor }

    /// What they signed that morning. Signing no trade means none.
    private var limits: CheckIn.Stop? {
        guard let checkIn = pit.checkIn(on: day) else { return nil }
        return checkIn.notTrading ? .init(loss: 0, trades: 0) : checkIn.stop
    }

    /// Put what was logged next to the question. The answer is still theirs.
    private var keptQuestion: String {
        let question = "Did you keep your limits?"
        guard let stop = limits, count > 0 else { return question }
        if stop.trades == 0 { return question + " You said you wouldn’t trade, and logged \(count.of("trade"))." }
        let trades = pit.ledger.trades(on: day)
        let lost = -trades.low
        if lost > stop.loss {
            return question + " You logged \(lost.dollars) lost against a \(stop.loss.dollars) stop."
        }
        if Closing.broken(trades, stop: stop) == .pastLoss {
            return question + " You reached your \(stop.loss.dollars) stop, then traded again."
        }
        if count > stop.trades {
            return question + " You logged \(count.of("trade")) against a limit of \(stop.trades)."
        }
        return question
    }

    private var sentence: [Phrase] {
        // The keyboard takes half the page, so the note is asked for on its own.
        if step == .note { return [.app("Next time,")] + (closing.note.isEmpty ? [.blank] : [.mine(closing.note)]) }
        var words: [Phrase] = []
        if let note = closing.goalNote {
            words = [.app("I told myself:"), .mine(note.ended), .app("I")]
            guard step != .goal, let goal = closing.goal else { return words + [.blank] }
            words = [.app("I told myself"), .mine("\(note.unended),"), .app("and"), .mine(goal.label + ".")]
        }
        if step == .traded { return words + [.app("I"), .blank] }
        if closing.traded {
            words += count > 0 ? [.app("I traded"), .mine(count.times), .app("and")] : [.app("I traded and")]
            guard step != .kept, closing.kept != nil else { return words + [.blank] }
            words += closing.result + [.app("It hit me")]
            guard step != .hit, let hit = closing.hit else { return words + [.blank] }
            words.append(.mine(hit.label + "."))
            // Only while it is asked for. What I read before signing is about me, not the account.
            if let account, step == .balance {
                let typed = fixing ? Int(digits) : nil
                return words + [.app("\(account.name) closed at"), typed.map { .mine($0.balance) } ?? .blank]
            }
        } else {
            words += [.app("I"), .mine("didn’t trade,"), .app("and that counts.")]
            if let setup = waitingFor {
                let said = setup.prefix(1).uppercased() + setup.dropFirst()
                if step == .waited { return words + [.app(said), .blank] }
                if let waited = closing.waited { words += [.app(said), .mine(waited.label + ".")] }
            }
        }
        return closing.note.isEmpty ? words : words + [.app("Next time,"), .mine(closing.note.ended)]
    }

    private func go(_ next: Step) {
        if next == .sign { closing.note = closing.note.trimmingCharacters(in: .whitespacesAndNewlines) }
        motion?.move()
        path.append(next)
    }
    private func back() {
        motion?.move()
        if fixing { fixing = false } else { path.removeLast() }
    }
    private func cancel() { pit.page = .tabs }

    private func save() {
        if closing.traded, let balance, let account {
            pit.ledger.update(account.id) { $0.type(balance: balance, closed: true) }
        }
        closing.signedAt = Clock.now
        pit.ledger.close(closing)
        pit.page = .tabs
    }
}

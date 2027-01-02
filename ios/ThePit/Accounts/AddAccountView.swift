import SwiftUI

/// Adding an account, as a sentence. Topstep and Apex rules are filled in; any other firm is typed.
struct AddAccountView: View {
    private enum Step { case firm, plan, name, start, maxLoss, rule, balance, highest }
    @Environment(Pit.self) private var pit
    @State private var path = [Step.firm]
    @State private var firm = ""
    @State private var plan: Plan?
    @State private var name = ""
    @State private var start: Int?
    @State private var maxLoss: Int?
    @State private var rule: LimitRule?
    @State private var balance: Int?
    @State private var digits = ""

    private var step: Step { path.last! }
    private var title: String { plan.map { "\($0.firm) \($0.name)" } ?? name }
    private var typed: Int? { Int(digits) }

    var body: some View {
        switch step {
        case .firm:
            ask([.app("It’s with"), .blank], 100) {
                Tray(question: "Which firm?") {
                    ForEach(Plan.firms, id: \.self) { option in
                        Answer(label: option, size: 46, height: 76) {
                            firm = option
                            go(.plan)
                        }
                    }
                    Answer(label: "another firm", size: 46, height: 76) {
                        plan = nil
                        go(.name)
                    }
                }
            }
        case .plan:
            ask([.app("It’s a"), .mine(firm), .blank], 64) {
                Tray(question: "Which one? Rules were read on \(firm)’s site on \(Plan.checked).") {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Plan.all.filter { $0.firm == firm }) { option in
                                Answer(label: option.name, size: 31, height: 52) { choose(option) }
                            }
                            Answer(label: "a different one", size: 31, height: 52) {
                                plan = nil
                                name = firm + " "
                                go(.name)
                            }
                        }
                    }
                    .frame(maxHeight: 380).fixedSize(horizontal: false, vertical: true).scrollIndicators(.visible)
                }
            }
        case .name:
            ask([.app("I call it"), name.trimmingCharacters(in: .whitespaces).isEmpty ? .blank : .mine(name)], 76) {
                Tray(question: taken ? "You already have one called that." : "What do you call it?") {
                    Line(label: "Firm and size", text: $name, limit: 30) { nameDone() }
                    Main(label: "That’s it", carries: false, action: nameDone).disabled(!named).padding(.vertical, 12)
                }
            }
        case .start:
            number([.app("\(title) started at")], "The balance on its first day. Some funded accounts start at $0.") {
                start = $0
                go(.maxLoss)
            }
        case .maxLoss:
            number([.app("The most it can lose is")], "The firm calls it maximum loss or drawdown.", above: 0) {
                maxLoss = $0
                go(.rule)
            }
        case .rule:
            RuleQuestion(name: title, maxLoss: maxLoss ?? 0, back: back, cancel: cancel) {
                rule = $0
                go(.balance)
            }
        case .balance:
            number(
                [.app("\(title) is at")],
                plan?.note ?? "The balance the firm shows now.",
                suggest: start,
                says: "It’s new, \((start ?? 0).balance)"
            ) { value in
                balance = value
                // A limit that follows has to know how high it has been.
                if rule?.follows == true, value != start { go(.highest) } else { save(highest: nil) }
            }
        case .highest:
            let top = max(start ?? 0, balance ?? 0)
            number(
                [.app(rule == .highestClose ? "Its highest close was" : "The highest it’s been is")],
                rule == .highestClose ? "End-of-day balances only." : "Count open profit, even if you gave it back.",
                suggest: top,
                says: "It was \(top.balance)",
                above: top - 1
            ) { save(highest: $0) }
        }
    }

    private func ask<T: View>(_ phrases: [Phrase], _ largest: CGFloat, @ViewBuilder _ tray: () -> T) -> some View {
        Asking(
            left: "New account",
            back: path.count > 1 ? back : nil,
            cancel: cancel,
            phrases: phrases,
            largest: largest,
            answers: tray
        )
    }

    private func number(
        _ words: [Phrase],
        _ question: String,
        suggest: Int? = nil,
        says: String = "",
        above: Int = .min,
        _ done: @escaping (Int) -> Void
    ) -> some View {
        let ready = typed.map { $0 > above } ?? false
        return ask(words + [typed.map { .mine($0.balance) } ?? .blank], 72) {
            Tray(
                question: typed != nil && !ready && above > 0
                    ? "It has to be at least \((above + 1).balance)." : question
            ) {
                Keypad(digits: $digits, minus: start == 0 && (step == .balance || step == .highest))
                Main(label: typed == nil && suggest != nil ? says : "That’s it", carries: false) {
                    if let typed { done(typed) } else if let suggest { done(suggest) }
                }
                .disabled(!ready && !(typed == nil && suggest != nil)).padding(.vertical, 8)
            }
        }
    }

    private var taken: Bool { pit.ledger.account(named: name.trimmingCharacters(in: .whitespaces)) != nil }
    private var named: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !taken }
    private func nameDone() {
        if named {
            name = name.trimmingCharacters(in: .whitespaces)
            go(.start)
        }
    }

    private func choose(_ option: Plan) {
        plan = option
        start = option.start
        maxLoss = option.maxLoss
        rule = option.rule
        go(.balance)
    }

    private func go(_ next: Step) {
        pit.motion.move()
        digits = ""
        path.append(next)
    }
    private func back() {
        pit.motion.move()
        digits = ""
        path.removeLast()
    }
    private func cancel() { pit.show(.accounts) }

    private func save(highest: Int?) {
        guard let start, let maxLoss, let rule, let balance else { return }
        var account =
            plan?.account(balance: balance, highest: highest)
            ?? PropAccount(name: title, start: start, maxLoss: maxLoss, rule: rule, balance: balance, highest: highest)
        account.name = pit.ledger.freeName(like: account.name)
        pit.ledger.add(account)
        pit.page = .account(account.id)
    }
}

import SwiftUI

/// Red rises in each account as its room runs out.
struct AccountsView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let accounts = pit.ledger.book.accounts
        Screen {
            TopBar(left: "Accounts") {
                Button("Fees and payouts") { pit.page = .money }.frame(minHeight: 44)
            }
        } content: {
            if accounts.isEmpty {
                VStack(alignment: .leading, spacing: 22) {
                    Words([.app("I haven’t"), .mine("added an account"), .app("yet.")], size: 72)
                    Words([.app("Add one and I’ll say how many dollars are left before it fails.")], size: 26)
                }
                .padding(.leading, 24).padding(.trailing, 20)
            } else {
                GeometryReader { area in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(accounts) { account in
                                Button { pit.page = .account(account.id) } label: {
                                    Band(account: account, day: pit.day).frame(minHeight: max(176, area.size.height / CGFloat(accounts.count)))
                                }
                                .buttonStyle(Pressed())
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        } panel: {
            Shout(label: "Add an account", size: accounts.isEmpty ? 44 : 27) { pit.page = .addAccount }
            Rule(faint: true)
        }
    }
}

extension PropAccount {
    /// How far the red has risen. Red means room is gone, so an account nobody can work out stays white and says so.
    func flood(on day: TradingDay) -> Double { room(on: day) == nil && !failed ? 0 : used(on: day) }

    func headline(_ day: TradingDay) -> String {
        if failed { return "Failed" }
        return room(on: day)?.dollars ?? "No idea"
    }

    func line(_ day: TradingDay) -> String {
        guard let limit else {
            if failed { return "Nothing left, by the number I typed. I don’t know its rules." }
            return room(on: day) == nil ? "Tell me how its limit moves and I’ll work it out." : "left, the way I typed it. I don’t know its rules."
        }
        if failed { return "It reached \(limit.balance)." }
        return rule == .highestBalance && !isLocked ? "left at most. It fails at \(limit.balance) or higher." : "left. It fails at \(limit.balance)."
    }
}

/// Keeps the edge of the red from running through words or a number, where it looks like a mistake.
/// It moves to the nearer side of whatever it would cut.
struct Clear {
    private var spots: [String: ClosedRange<CGFloat>] = [:]
    var height: CGFloat = 1

    mutating func keep(_ name: String, _ frame: CGRect) {
        // The $ and the comma of a big number reach below its line.
        spots[name] = frame.minY - 3...frame.maxY + 3 + (name == "number" ? frame.height * 0.1 : 0)
    }

    func amount(_ real: Double) -> Double {
        guard real > 0, real < 1, height > 1 else { return real }
        // Spots that touch count as one.
        let joined = spots.values.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: [ClosedRange<CGFloat>]()) { all, next in
            if let last = all.last, last.upperBound >= next.lowerBound { all[all.count - 1] = last.lowerBound...max(last.upperBound, next.upperBound) } else { all.append(next) }
        }
        let edge = height * (1 - real)
        guard let spot = joined.first(where: { $0.contains(edge) }) else { return real }
        let side = edge - spot.lowerBound < spot.upperBound - edge ? spot.lowerBound : spot.upperBound
        return min(1, max(0, 1 - side / height))
    }
}

private extension View {
    func clear(_ name: String, _ clear: Binding<Clear>) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named("band")) } action: { clear.wrappedValue.keep(name, $0) }
    }
}

private struct Band: View {
    let account: PropAccount
    let day: TradingDay
    @State private var clear = Clear()

    var body: some View {
        Flooded(amount: clear.amount(account.flood(on: day))) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(faint: true)
                Text(account.name).font(.pitLabel(20)).lineLimit(1).minimumScaleFactor(0.6).clear("name", $clear).padding(.top, 12).padding(.horizontal, 24)
                Huge(text: account.headline(day), largest: 88).clear("number", $clear).padding(.top, 10).padding(.horizontal, 24)
                Text(account.line(day)).font(.pitLabel(18)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .clear("line", $clear)
                    .padding(.top, 12).padding(.horizontal, 24)
                Spacer(minLength: 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .coordinateSpace(.named("band"))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { clear.height = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(account.name), \(account.headline(day)) \(account.line(day))")
        .accessibilityAddTraits(.isButton)
    }
}

struct AccountView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var clear = Clear()

    var body: some View {
        if let account = pit.ledger.account(id) {
            Screen {
                EmptyView()
            } content: {
                ZStack(alignment: .top) {
                    Flooded(amount: clear.amount(account.flood(on: pit.day))) { words(account) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { clear.height = $0 }
                    // Buttons sit outside the flooded copy so each exists once.
                    bar(account)
                }
            } panel: {
                Main(label: account.rule == .unknown ? "Tell me its rules" : "Update the balance") {
                    pit.page = account.rule == .unknown ? .rules(id) : .balance(id)
                }
                .padding(.bottom, 4)
            }
        } else {
            Color.white.onAppear { pit.show(.accounts) }
        }
    }

    private func bar(_ account: PropAccount) -> some View {
        let red = account.flood(on: pit.day) > 0.94
        return TopBar(left: "") { Button("Change rules") { pit.page = .rules(id) }.frame(minHeight: 44) }
            .overlay(alignment: .leading) {
                Button("Accounts") { pit.show(.accounts) }.font(.pitLabel(15)).frame(minHeight: 44).padding(.leading, 24)
            }
            .foregroundStyle(red ? .white : Color.pit)
    }

    private func words(_ account: PropAccount) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Words([.app(account.failed || account.room(on: pit.day) == nil ? account.name : "\(account.name) has")], size: 38).clear("name", $clear)
                Huge(text: account.headline(pit.day)).clear("number", $clear).padding(.vertical, 4)
                if account.room(on: pit.day) != nil, !account.failed { Words([.app(account.rule == .highestBalance && !account.isLocked ? "left at most." : "left before it fails.")], size: 38).clear("line", $clear) }
                VStack(alignment: .leading, spacing: 14) {
                    Words(explain(account), size: 25).clear("why", $clear)
                    if let more = account.toTarget, account.rule != .unknown, !account.failed {
                        Words(more == 0 ? [.app("It’s at"), .mine("the target.")] : [.app("I need"), .mine(more.dollars), .app("more to pass.")], size: 25)
                    }
                    if let daily = account.dailyLoss { Words([.app("The firm stops me at"), .mine(daily.dollars), .app("lost in one day.")], size: 25) }
                    if let checked = account.rulesChecked { Text("Rules read on the firm’s site on \(checked).").font(.pitLabel(15)) }
                }
                .padding(.top, 14)
            }
            .padding(.top, 48).padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            // Measured from the top of the words, so the red stays still while they scroll.
            .coordinateSpace(.named("band"))
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func explain(_ account: PropAccount) -> [Phrase] {
        guard let limit = account.limit else {
            return [.app("I don’t know how its limit moves, so I won’t guess. The firm’s dashboard shows it as maximum loss limit or trailing drawdown.")]
        }
        var words: [Phrase] = [.app("It’s at"), .mine(account.balance.balance), .app("and fails at"), .mine(limit.balance + ".")]
        if account.isLocked { return words + [.app("That line has"), .mine("stopped moving.")] }
        switch account.rule {
        case .fixed: words += [.app("That line"), .mine("never moves.")]
        case .highestClose, .highestBalance:
            words += [.app("That line"), .mine(account.rule.label + ","), .app(account.mark.balance + (account.lock == nil ? "." : ","))]
            if let lock = account.lock { words += [.app("and stops rising at"), .mine(lock.balance + ".")] }
            if account.rule == .highestBalance { words.append(.app("Open profit counts, so check it after a big winner.")) }
        case .unknown: break
        }
        return words
    }
}

/// Digits typed for a balance, which may be below zero on funded accounts that start at $0.
private func dollars(_ digits: String) -> Int? { Int(digits) }

/// What the firm shows right now, or where it closed.
struct BalanceView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var digits = ""

    var body: some View {
        if let account = pit.ledger.account(id) {
            let typed = dollars(digits)
            Asking(left: account.name, cancel: { pit.page = .account(id) },
                   phrases: [.app("\(account.name) is at"), typed.map { .mine($0.balance) } ?? .blank], largest: 76) {
                Tray(question: "It was at \(account.balance.balance).") {
                    Keypad(digits: $digits, minus: account.start == 0)
                    Main(label: "It closed there", carries: false) { save(true) }.disabled(typed == nil).padding(.top, 6)
                    Plain(label: "I’m still in the session") { save(false) }.disabled(typed == nil).frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func save(_ closed: Bool) {
        guard let new = dollars(digits), let account = pit.ledger.account(id) else { return }
        // The signed check-in, or a trade today, already said what this account had. Any extra drop is from today.
        let known = pit.checkIn.signedAt != nil && (account.name == pit.checkIn.account?.name || pit.ledger.trades(on: pit.day).contains { $0.account == id })
        pit.ledger.update(id) { $0.type(balance: new, closed: closed, counts: known) }
        pit.page = .account(id)
    }
}

/// Every number a firm could change, and the way out.
struct RulesView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    private enum Field: Equatable { case name, rule, maxLoss, limit, balance, highest, lock, target, daily }
    @State private var editing: Field?
    @State private var digits = ""
    @State private var name = ""
    @State private var removing = false
    /// An account known only by its room, while its rules are being told. Nothing is kept until they add up.
    @State private var draft: PropAccount?
    @State private var left: Int?

    var body: some View {
        if let account = pit.ledger.account(id) {
            if let editing { edit(editing, draft ?? account) } else { list(account) }
        } else {
            Color.white.onAppear { pit.show(.accounts) }
        }
    }

    private func list(_ account: PropAccount) -> some View {
        Screen {
            TopBar(left: account.name) { Button("Done") { pit.page = .account(id) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(spacing: 0) {
                    row("Name", account.name) { name = account.name; show(.name) }
                    row("The limit", account.rule.label) { show(.rule) }
                    if account.rule != .unknown {
                        row("Most it can lose", account.maxLoss.dollars) { open(.maxLoss) }
                        row("It fails at", account.limit?.balance ?? "") { open(.limit) }
                        if account.rule.follows {
                            row(account.rule == .highestClose ? "Highest close" : "Highest balance", account.mark.balance) { open(.highest) }
                            row("The limit stops at", account.lock?.balance ?? "never") { open(.lock) }
                        }
                    }
                    row("Profit target", account.target?.dollars ?? "none") { open(.target) }
                    row("Firm’s daily limit", account.dailyLoss?.dollars ?? "none") { open(.daily) }
                    Rule()
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
        } panel: {
            Plain(label: "Remove this account") { removing = true }
            Rule(faint: true)
        }
        .confirmationDialog("Remove \(account.name)?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) {
                pit.ledger.change { $0.accounts.removeAll { $0.id == id } }
                pit.show(.accounts)
            }
        } message: { Text("Its trades stay in the log.") }
    }

    private func row(_ label: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Rule()
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.pitLabel(17))
                    Spacer(minLength: 12)
                    Text(value).font(.pitBold(23)).tracking(-0.5).multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.7)
                }
                .frame(minHeight: 56)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
        .accessibilityHint("Changes it")
        .accessibilityAddTraits(.isButton)
    }

    /// From the list to a question is another page. From one question to the next, the sentence carries on.
    private func show(_ field: Field?) {
        if editing == nil || field == nil { pit.motion.cross() } else { pit.motion.move() }
        editing = field
    }

    private func open(_ field: Field) { digits = ""; show(field) }

    @ViewBuilder private func edit(_ field: Field, _ account: PropAccount) -> some View {
        switch field {
        case .name:
            Asking(left: "Name", cancel: { show(nil) }, phrases: [.app("I call it"), name.isEmpty ? .blank : .mine(name)], largest: 76) {
                Tray {
                    Line(label: "Name", text: $name, limit: 30) { rename(account) }
                    Main(label: "Keep it", carries: false) { rename(account) }.padding(.vertical, 12)
                }
            }
        case .rule:
            RuleQuestion(name: account.name, maxLoss: account.maxLoss, cancel: { show(nil) }) { rule in
                // An account known only by its room has no numbers yet.
                if rule != .unknown, account.maxLoss == 0 {
                    left = account.room(on: pit.day)
                    var new = account
                    new.setRule(rule, maxLoss: 0, lock: nil, highest: max(new.mark, new.balance))
                    draft = new
                    open(.maxLoss)
                } else {
                    pit.ledger.update(id) { $0.setRule(rule, maxLoss: $0.maxLoss, lock: $0.lock, highest: max($0.mark, $0.balance)) }
                    show(nil)
                }
            }
        default:
            number(field, account)
        }
    }

    private func number(_ field: Field, _ account: PropAccount) -> some View {
        let typed = Int(digits)
        let (words, question): (String, String) = switch field {
        case .maxLoss: ("The most it can lose is", "The firm calls it maximum loss or drawdown.")
        case .limit: ("It fails at", "Copy the number from the firm’s dashboard.")
        case .balance: ("It’s at", "The balance the firm shows now.")
        case .highest: (account.rule == .highestClose ? "Its highest close was" : "The highest it’s been is", account.rule == .highestClose ? "End-of-day balances only." : "Open profit counts.")
        case .lock: ("The limit stops rising at", "Often the starting balance.")
        case .target: ("To pass I need", "Profit, not balance.")
        default: ("The firm stops me for the day at", "Dollars lost in one day.")
        }
        let optional = field == .lock || field == .target || field == .daily
        return Asking(left: account.name, cancel: { show(nil); draft = nil }, phrases: [.app(words), typed.map { .mine($0.balance) } ?? .blank], largest: 72) {
            Tray(question: question) {
                Keypad(digits: $digits, minus: account.start == 0 && (field == .limit || field == .highest || field == .balance))
                Main(label: "Keep it", carries: false) { keep(field, typed, account) }.disabled(typed == nil).padding(.top, 6).padding(.bottom, optional ? 0 : 8)
                if optional { Plain(label: field == .lock ? "It never stops" : "There isn’t one") { keep(field, nil, account) }.frame(maxWidth: .infinity) }
            }
        }
    }

    private func rename(_ account: PropAccount) {
        let new = name.trimmingCharacters(in: .whitespaces)
        if !new.isEmpty, pit.ledger.account(named: new) == nil {
            pit.ledger.change { book in
                for i in book.accounts.indices where book.accounts[i].id == id { book.accounts[i].name = new }
                for i in book.money.indices where book.money[i].account == account.name { book.money[i].account = new }
                if book.taken?.account.name == account.name { book.taken?.account.name = new }
            }
            pit.store.rename(account: account.name, to: new)
        }
        show(nil)
    }

    private func keep(_ field: Field, _ value: Int?, _ account: PropAccount) {
        if let draft { return tell(field, value, draft) }
        pit.ledger.update(id) { edited in
            switch field {
            case .maxLoss: if let value, value > 0 { edited.maxLoss = value }
            case .limit: if let value { edited.type(limit: value) }
            case .highest: if let value { edited.type(highest: value) }
            case .lock: edited.lock = value
            case .target: edited.target = value
            case .daily: edited.dailyLoss = value
            case .name, .rule, .balance: break
            }
        }
        show(nil)
    }

    /// The most it can lose, then where it fails, then its balance unless the room left already says it.
    private func tell(_ field: Field, _ value: Int?, _ account: PropAccount) {
        guard let value else { return }
        var new = account
        switch field {
        case .maxLoss:
            guard value > 0 else { return }
            new.maxLoss = value
            draft = new
            return open(.limit)
        case .limit:
            new.type(limit: value)
            if new.rule == .fixed { new.start = value + new.maxLoss }
            guard let left else { draft = new; return open(.balance) }
            new.type(room: left)
        default:
            new.type(balance: value, closed: false)
        }
        pit.ledger.update(id) { $0 = new }
        draft = nil
        show(nil)
    }
}

struct RuleQuestion: View {
    let name: String
    let maxLoss: Int
    var back: (() -> Void)?
    let cancel: () -> Void
    let choose: (LimitRule) -> Void

    var body: some View {
        Asking(left: name, back: back, cancel: cancel,
               phrases: [.app("My"), .mine(name)] + (maxLoss > 0 ? [.app("can lose"), .mine(maxLoss.dollars + "."), .app("The limit"), .blank] : [.app("has a limit that"), .blank]), largest: 58) {
            Tray(question: "How does the limit move?") {
                ForEach(LimitRule.allCases, id: \.self) { rule in
                    Flying(text: rule.label, across: false) { choose(rule) } words: { lifts in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(rule.label).font(.pitBold(29)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.6).modifier(lifts)
                            if rule == .highestBalance { Text("even open profit, before I close the trade").font(.pitLabel(16)) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                        .contentShape(Rectangle())
                        .modifier(Arrives())
                    }
                }
            }
        }
    }
}

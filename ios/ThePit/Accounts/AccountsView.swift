import SwiftUI

/// What each account has left to lose. Everything else is on its own page.
struct AccountsView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let accounts = pit.ledger.book.accounts
        Screen {
            TabTitle(title: "Accounts") {}
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    if accounts.isEmpty { empty }
                    ForEach(accounts) { account in
                        Block {
                            if account.room(on: pit.day) == nil, !account.failed {
                                withoutRules(account)
                            } else {
                                WhatIsLeft(account: account, day: pit.day) { pit.page = .account(account.id) }
                            }
                        }
                    }
                    Block { BlockRow(name: "Fees and payouts", symbol: .fees) { pit.page = .money } }
                    if !accounts.isEmpty { withoutAccount }
                    if let removed = pit.ledger.returnableAccount {
                        Plain(label: "Bring back \(removed.name)") { pit.ledger.bringBackAccount() }
                    }
                }
                .padding(.vertical, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.ground)
        } panel: {
            BottomAction(label: "Add an account") { pit.page = .addAccount }
            Rule(faint: true)
        }
    }

    /// Trades left behind by an account that was removed. Gone once they have another, or I said they have none.
    @ViewBuilder private var withoutAccount: some View {
        let count = pit.ledger.book.tradesWithoutTheirAccount.count
        if count > 0 {
            Block {
                BlockRow(name: "\(count.of("trade")) from a removed account", value: "Move") {
                    pit.page = .tradesWithoutAccount
                }
            }
        }
    }

    private func withoutRules(_ account: PropAccount) -> some View {
        BlockRow(name: account.nameBesideSize, accountSize: account.sizeLabel, value: "Add its rules") {
            pit.page = .account(account.id)
        }
        .accessibilityLabel("\(account.name), Add its rules")
    }

    private var empty: some View {
        Block {
            Words([.app("I haven’t"), .mine("added an account"), .app("yet.")], size: 42)
                .padding(.horizontal, 14).padding(.top, 20)
            Words([.app("Add one and I’ll say how many dollars are left before it fails.")], size: 22)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 20)
        }
    }
}

extension PropAccount {
    /// The share of the room that is left, from 0 to 1. Nil when nobody can work it out.
    func shareLeft(on day: TradingDay) -> Double? {
        guard room(on: day) != nil, maxLoss > 0 else { return nil }
        return 1 - used(on: day)
    }

    /// "50K" for the tile. A funded account can start at $0, so then it is read from the name, if it is there.
    var sizeLabel: String? {
        if start >= 1_000 { return AccountTile.shortSize(start) }
        return name.firstMatch(of: #/\d+K/#).map { String($0.output) }
    }

    /// "Topstep Combine" for "Topstep 50K Combine", because the tile beside it already says the size.
    var nameBesideSize: String {
        guard let sizeLabel else { return name }
        let words = name.split(separator: " ").filter { $0.uppercased() != sizeLabel }
        return words.isEmpty ? name : words.joined(separator: " ")
    }

    /// The big words: dollars, or that it has failed.
    func headline(_ day: TradingDay) -> String {
        if failed { return "Failed" }
        return room(on: day)?.dollars ?? "No idea"
    }

    /// What the big words mean.
    func line(_ day: TradingDay) -> String {
        if failed { return limit.map { "It reached \($0.balance)." } ?? "Nothing left, by the number I typed." }
        if room(on: day) == nil { return "I can’t say what’s left until I know how its limit moves." }
        if limit == nil { return "left, the way I typed it" }
        return rule == .highestBalance && !isLocked ? "left at most before it fails" : "left before it fails"
    }
}

/// One account in the list: its name, the dollars, and a bar for the share that is left.
private struct WhatIsLeft: View {
    let account: PropAccount
    let day: TradingDay
    let open: () -> Void
    @Environment(\.pitWidth) private var width

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    if let size = account.sizeLabel { AccountTile(label: size) }
                    Text(account.nameBesideSize).font(.pitButton(17)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(
                        true
                    )
                }
                BigNumber(text: account.headline(day), size: 72, width: max(width - 20, 100)).padding(.top, 20)
                Text(account.line(day))
                    .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                    .multilineTextAlignment(.leading)
                    .padding(.top, 10)
                if let share = account.shareLeft(on: day) { RoomBar(left: share).padding(.top, 18) }
            }
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(account.name), \(account.headline(day)) \(account.line(day))")
        .accessibilityAddTraits(.isButton)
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
            Asking(
                left: account.name,
                cancel: { pit.page = .account(id) },
                phrases: [.app("\(account.name) is at"), typed.map { .mine($0.balance) } ?? .blank],
                largest: 76
            ) {
                Tray(question: "It was at \(account.balance.balance).") {
                    Keypad(digits: $digits, minus: account.start == 0)
                    Main(label: "It closed there", carries: false) { save(true) }.disabled(typed == nil).padding(
                        .top,
                        6
                    )
                    Plain(label: "I’m still in the session") { save(false) }.disabled(typed == nil).frame(
                        maxWidth: .infinity
                    )
                }
            }
        }
    }

    private func save(_ closed: Bool) {
        guard let balance = dollars(digits), pit.ledger.account(id) != nil else { return }
        pit.ledger.type(balance: balance, for: id, closed: closed, checkIn: pit.checkIn)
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
            Color.paper.onAppear { pit.show(.accounts) }
        }
    }

    private func list(_ account: PropAccount) -> some View {
        Screen {
            BackBar(to: "Account") {
                pit.page = .account(id)
            } trailing: {
                MoreMenu { Button("Remove this account", role: .destructive) { removing = true } }
            }
            PageTitle(text: "How its limit moves")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block { Words(explain(account), size: 20).padding(.horizontal, 14).padding(.vertical, 16) }
                    Block { limitRows(account) }
                    Block {
                        row("Profit target", account.target?.dollars ?? "none") { open(.target) }
                        Hair()
                        row("Firm’s daily limit", account.dailyLoss?.dollars ?? "none") { open(.daily) }
                        Hair()
                        row("Name", account.name) {
                            name = account.name
                            show(.name)
                        }
                    }
                    if let checked = account.rulesChecked {
                        Text("Rules read on the firm’s site on \(checked).").font(.pitLabel(15)).foregroundStyle(
                            Color.soft
                        )
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
        .confirmationDialog("Remove \(account.name)?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) {
                pit.ledger.remove(account: id)
                if pit.tradeFilter.account == id { pit.tradeFilter.account = nil }
                pit.show(.accounts)
            }
        } message: {
            Text(whatStays)
        }
    }

    private var whatStays: String {
        let count = pit.ledger.book.trades.filter { $0.account == id }.count
        guard count > 0 else { return "It has no trades." }
        if count == 1 { return "Its trade stays in the journal. You can move it to another account." }
        return "Its \(count) trades stay in the journal. You can move them to another account."
    }

    @ViewBuilder private func limitRows(_ account: PropAccount) -> some View {
        row("The limit", account.rule.label) { show(.rule) }
        if account.rule != .unknown {
            Hair()
            row("Most it can lose", account.maxLoss.dollars) { open(.maxLoss) }
            Hair()
            row("It fails at", account.limit?.balance ?? "") { open(.limit) }
        }
        if account.rule.follows {
            Hair()
            row(account.rule == .highestClose ? "Highest close" : "Highest balance", account.mark.balance) {
                open(.highest)
            }
            Hair()
            row("The limit stops at", account.lock?.balance ?? "never") { open(.lock) }
        }
    }

    private func row(_ label: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        BlockRow(name: label, value: value, strong: true, action: action)
            .accessibilityLabel("\(label), \(value)")
            .accessibilityHint("Changes it")
    }

    private func explain(_ account: PropAccount) -> [Phrase] {
        guard let limit = account.limit else {
            return [
                .app(
                    "I don’t know how its limit moves, so I won’t guess. The firm’s dashboard shows it as maximum loss limit or trailing drawdown."
                )
            ]
        }
        var words: [Phrase] = [
            .app("It’s at"), .mine(account.balance.balance), .app("and fails at"), .mine(limit.balance + "."),
        ]
        if account.isLocked { return words + [.app("That line has"), .mine("stopped moving.")] }
        switch account.rule {
        case .fixed: words += [.app("That line"), .mine("never moves.")]
        case .highestClose, .highestBalance:
            words += [
                .app("That line"), .mine(account.rule.label + ","),
                .app(account.mark.balance + (account.lock == nil ? "." : ",")),
            ]
            if let lock = account.lock { words += [.app("and stops rising at"), .mine(lock.balance + ".")] }
            if account.rule == .highestBalance {
                words.append(.app("Open profit counts, so check it after a big winner."))
            }
        case .unknown: break
        }
        return words
    }

    /// From the list to a question is another page. From one question to the next, the sentence carries on.
    private func show(_ field: Field?) {
        if editing == nil || field == nil { pit.motion.cross() } else { pit.motion.move() }
        editing = field
    }

    private func open(_ field: Field) {
        digits = ""
        show(field)
    }

    @ViewBuilder private func edit(_ field: Field, _ account: PropAccount) -> some View {
        switch field {
        case .name:
            Asking(
                left: "Name",
                cancel: { show(nil) },
                phrases: [.app("I call it"), name.isEmpty ? .blank : .mine(name)],
                largest: 76
            ) {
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
                    pit.ledger.update(id) {
                        $0.setRule(rule, maxLoss: $0.maxLoss, lock: $0.lock, highest: max($0.mark, $0.balance))
                    }
                    show(nil)
                }
            }
        default:
            number(field, account)
        }
    }

    private func number(_ field: Field, _ account: PropAccount) -> some View {
        let typed = Int(digits)
        let (words, question): (String, String) =
            switch field {
            case .maxLoss: ("The most it can lose is", "The firm calls it maximum loss or drawdown.")
            case .limit: ("It fails at", "Copy the number from the firm’s dashboard.")
            case .balance: ("It’s at", "The balance the firm shows now.")
            case .highest:
                (
                    account.rule == .highestClose ? "Its highest close was" : "The highest it’s been is",
                    account.rule == .highestClose ? "End-of-day balances only." : "Open profit counts."
                )
            case .lock: ("The limit stops rising at", "Often the starting balance.")
            case .target: ("To pass I need", "Profit, not balance.")
            default: ("The firm stops me for the day at", "Dollars lost in one day.")
            }
        let optional = field == .lock || field == .target || field == .daily
        return Asking(
            left: account.name,
            cancel: {
                show(nil)
                draft = nil
            },
            phrases: [.app(words), typed.map { .mine($0.balance) } ?? .blank],
            largest: 72
        ) {
            Tray(question: question) {
                Keypad(
                    digits: $digits,
                    minus: account.start == 0 && (field == .limit || field == .highest || field == .balance)
                )
                Main(label: "Keep it", carries: false) { keep(field, typed, account) }.disabled(typed == nil).padding(
                    .top,
                    6
                ).padding(.bottom, optional ? 0 : 8)
                if optional {
                    Plain(label: field == .lock ? "It never stops" : "There isn’t one") { keep(field, nil, account) }
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func rename(_ account: PropAccount) {
        let new = name.trimmingCharacters(in: .whitespaces)
        if !new.isEmpty, pit.ledger.account(named: new) == nil {
            pit.ledger.renameAccount(id, to: new)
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
            guard let left else {
                draft = new
                return open(.balance)
            }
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
        Asking(
            left: name,
            back: back,
            cancel: cancel,
            phrases: [.app("My"), .mine(name)]
                + (maxLoss > 0
                    ? [.app("can lose"), .mine(maxLoss.dollars + "."), .app("The limit"), .blank]
                    : [.app("has a limit that"), .blank]),
            largest: 58
        ) {
            Tray(question: "How does the limit move?") {
                ForEach(LimitRule.allCases, id: \.self) { rule in
                    Flying(text: rule.label, across: false) {
                        choose(rule)
                    } words: { lifts in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(rule.label).font(.pitBold(29)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.6)
                                .modifier(lifts)
                            if rule == .highestBalance {
                                Text("even open profit, before I close the trade").font(.pitLabel(16))
                            }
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

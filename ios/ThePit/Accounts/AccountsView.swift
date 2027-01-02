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

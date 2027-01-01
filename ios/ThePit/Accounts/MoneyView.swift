import SwiftUI

/// Fees against payouts, said plainly.
struct MoneyView: View {
    @Environment(Pit.self) private var pit
    @State private var removing: Money?

    var body: some View {
        let year = pit.day.year
        let items = pit.ledger.book.money.filter { $0.day.year == year }
        Screen {
            BackBar(to: "Accounts") { pit.show(.accounts) } trailing: {}
            PageTitle(text: "Fees and payouts")
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Words([.app("This year I’ve paid")], size: 32)
                    Huge(text: total(items, .fee).dollars, largest: 128)
                    Words([.app("in fees and been paid")], size: 32).padding(.top, 8)
                    Huge(text: total(items, .payout).dollars, largest: 128)
                    VStack(spacing: 0) {
                        ForEach(items.sorted { $0.day > $1.day }) { item in row(item) }
                    }
                    .padding(.top, 14)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
        } panel: {
            HStack {
                Plain(label: "I paid a fee") { pit.page = .entry(.fee) }
                Spacer()
                Plain(label: "I got paid") { pit.page = .entry(.payout) }
            }
            Rule(faint: true)
        }
        .confirmationDialog("Remove this?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) { if let removing { pit.ledger.remove(removing) }; removing = nil }
        }
    }

    private func total(_ items: [Money], _ kind: Money.Kind) -> Int { items.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount } }

    private func row(_ item: Money) -> some View {
        Button { removing = item } label: {
            VStack(spacing: 0) {
                Rule()
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text((item.kind == .fee ? -item.amount : item.amount).signedDollars).font(.pitBold(32)).tracking(-1.3)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(width: 124, alignment: .leading)
                    Text("\(item.kind == .fee ? "Fee" : "Payout")\(item.account.isEmpty ? "" : ", " + item.account)").font(.pitLabel(18)).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Text(item.day.short).font(.pitLabel(16))
                }
                .padding(.vertical, 10).frame(minHeight: 58)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .combine)
    }
}

struct EntryView: View {
    let kind: Money.Kind
    @Environment(Pit.self) private var pit
    @State private var digits = ""
    @State private var choosing = false

    private var amount: Int { Int(digits) ?? 0 }

    var body: some View {
        let words: [Phrase] = kind == .fee ? [.app("I paid")] : [.app("I got paid")]
        if choosing {
            Asking(left: "", back: { pit.motion.move(); choosing = false }, cancel: { pit.page = .money },
                   phrases: words + [.mine(amount.dollars), .app(kind == .fee ? "for" : "from"), .blank], largest: 72) {
                Tray(question: kind == .fee ? "What was it for?" : "Which account? Its balance goes down by \(amount.dollars).") {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(pit.ledger.book.accounts) { account in Answer(label: account.name, size: 31, height: 56) { save(account.name) } }
                            Answer(label: "something else", size: 31, height: 56) { save("") }
                        }
                    }
                    .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Asking(left: kind == .fee ? "Fee" : "Payout", cancel: { pit.page = .money }, phrases: words + [amount > 0 ? .mine(amount.dollars) : .blank], largest: 108) {
                Tray {
                    Keypad(digits: $digits)
                    Main(label: amount > 0 ? "\(amount.dollars)" : "How much?") { if pit.ledger.book.accounts.isEmpty { save("") } else { pit.motion.move(); choosing = true } }
                        .disabled(amount == 0).padding(.vertical, 8)
                }
            }
        }
    }

    private func save(_ account: String) {
        pit.ledger.add(Money(kind: kind, amount: amount, account: account, day: pit.day))
        pit.page = .money
    }
}

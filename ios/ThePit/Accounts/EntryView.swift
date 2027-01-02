import SwiftUI

/// Writing down a fee or a payout: how much, then for which account.
struct EntryView: View {
    let kind: Money.Kind
    @Environment(Pit.self) private var pit
    @State private var digits = ""
    @State private var choosing = false

    private var amount: Int { Int(digits) ?? 0 }

    var body: some View {
        let words: [Phrase] = kind == .fee ? [.app("I paid")] : [.app("I got paid")]
        if choosing {
            Asking(
                left: "",
                back: {
                    pit.motion.move()
                    choosing = false
                },
                cancel: { pit.page = .money },
                phrases: words + [.mine(amount.dollars), .app(kind == .fee ? "for" : "from"), .blank],
                largest: 72
            ) {
                Tray(
                    question: kind == .fee
                        ? "What was it for?" : "Which account? Its balance goes down by \(amount.dollars)."
                ) {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(pit.ledger.book.accounts) { account in
                                Answer(label: account.name, size: 31, height: 56) { save(account.name) }
                            }
                            Answer(label: "something else", size: 31, height: 56) { save("") }
                        }
                    }
                    .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Asking(
                left: kind == .fee ? "Fee" : "Payout",
                cancel: { pit.page = .money },
                phrases: words + [amount > 0 ? .mine(amount.dollars) : .blank],
                largest: 108
            ) {
                Tray {
                    Keypad(digits: $digits)
                    Main(label: amount > 0 ? "\(amount.dollars)" : "How much?") {
                        if pit.ledger.book.accounts.isEmpty {
                            save("")
                        } else {
                            pit.motion.move()
                            choosing = true
                        }
                    }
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

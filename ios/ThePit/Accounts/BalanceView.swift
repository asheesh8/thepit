import SwiftUI

/// Digits typed for a balance, which may be below zero on funded accounts that start at $0.
func dollars(_ digits: String) -> Int? { Int(digits) }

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

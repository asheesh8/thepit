import SwiftUI

/// Says which account some trades belong to: one trade from its own page, or all those whose account was removed.
struct TradeAccountView: View {
    let trades: [Trade]
    /// The name of the page this goes back to, and the page itself.
    let back: String
    let way: Page
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            BackBar(to: back) {
                pit.page = way
            } trailing: {
            }
            PageTitle(text: "Which account?", note: trades.count == 1 ? trades[0].name : trades.count.of("trade"))
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block {
                        ForEach(pit.ledger.book.accounts) { account in
                            row(account)
                            Hair()
                        }
                        BlockRow(name: "No account", value: hasNone ? "Now" : "") { choose(nil) }
                    }
                    Text("A balance changes too, unless you typed it after the trade.")
                        .font(.pitLabel(15)).foregroundStyle(Color.soft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 26)
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }

    private var hasNone: Bool { trades.allSatisfy { $0.account == nil } }

    private func row(_ account: PropAccount) -> some View {
        let isNow = trades.allSatisfy { $0.account == account.id }
        return BlockRow(
            name: account.nameBesideSize,
            accountSize: account.sizeLabel,
            value: isNow ? "Now" : ""
        ) {
            choose(account.id)
        }
        .accessibilityLabel(isNow ? "\(account.name), now" : account.name)
    }

    private func choose(_ account: UUID?) {
        pit.ledger.move(trades, to: account)
        pit.page = way
    }
}

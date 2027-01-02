import SwiftUI

/// One account: what is left before it fails, drawn to scale.
struct AccountView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.pitWidth) private var width

    var body: some View {
        if let account = pit.ledger.account(id) {
            Screen {
                BackBar(to: "Accounts") {
                    pit.show(.accounts)
                } trailing: {
                }
                PageTitle(text: account.name)
            } content: {
                ScrollView {
                    VStack(spacing: 12) {
                        whatIsLeft(account)
                        rows(account)
                    }
                    .padding(.vertical, 12)
                }
                .background(Color.ground)
            } panel: {
                if account.rule == .unknown {
                    PanelButton(label: "Tell me its rules") { pit.page = .rules(id) }.padding(.bottom, 4)
                } else {
                    PanelButton(label: "Update the balance") { pit.page = .balance(id) }.padding(.bottom, 4)
                }
            }
        } else {
            Color.paper.onAppear { pit.show(.accounts) }
        }
    }

    private func whatIsLeft(_ account: PropAccount) -> some View {
        Block {
            VStack(alignment: .leading, spacing: 0) {
                BigNumber(text: account.headline(pit.day), size: 120, width: max(width - 20, 100))
                Text(account.line(pit.day))
                    .font(.custom(PitFont.regular, size: 22, relativeTo: .body))
                    .padding(.top, 14)
                if let scale = AccountScale(account) { ScaleView(scale: scale).padding(.top, 28) }
            }
            .padding(.horizontal, 14).padding(.top, 24).padding(.bottom, 20)
        }
    }

    private func rows(_ account: PropAccount) -> some View {
        Block {
            if account.rule != .unknown {
                BlockRow(name: "Balance", value: account.balance.balance) { pit.page = .balance(id) }
                Hair()
                BlockRow(name: "How its limit moves") { pit.page = .rules(id) }
                Hair()
            }
            BlockRow(name: "Fees and payouts") { pit.page = .money }
        }
    }
}

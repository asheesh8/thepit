import SwiftUI

/// What I signed this morning, opened from the one line on Today.
struct PlanView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            BackBar(to: "Today") {
                pit.page = .tabs
            } trailing: {
            }
            PageTitle(text: "My plan for \(pit.day.name)")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    SignedSlip(checkIn: pit.checkIn, number: pit.store.signed.count)
                    Block {
                        BlockRow(name: "How I slept and felt", symbol: .sleep) { pit.page = .checkIn }
                        Hair()
                        BlockRow(name: "News and sessions", symbol: .news) { pit.page = .market }
                    }
                    if let account = pit.state.account, account.rule == .highestBalance, !account.isLocked {
                        Block {
                            BlockRow(
                                name: account.name,
                                value: "It counts open profit, so it may have less room than I show.",
                                style: .over
                            )
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }
}

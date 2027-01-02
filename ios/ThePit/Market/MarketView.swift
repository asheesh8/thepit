import SwiftUI

/// The News and sessions page: the session clock, and the next big news. Everything else is one tap further.
struct MarketView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            VStack(spacing: 0) {
                BackBar(to: cameFrom, back: goBack) { EmptyView() }
                TitleBar(title: "News and sessions") { EmptyView() }
                Hair()
            }
        } content: {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    page(Market(day: pit.day, now: Clock.now))
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.ground)
        } panel: {
        }
    }

    private var cameFrom: String {
        switch pit.waysBack.fromNews {
        case .settings: "Settings"
        case .plan: "My plan"
        default: pit.under
        }
    }

    private func goBack() {
        pit.page = pit.waysBack.fromNews
    }

    private func page(_ market: Market) -> some View {
        VStack(spacing: 12) {
            Block {
                SessionClock(market: market)
                    .padding(.vertical, 8)
            }
            Block {
                BlockRow(name: "Next big news", value: market.nextBigNews, style: .over, action: openList)
            }
        }
        .padding(.vertical, 12)
    }

    private func openList() {
        pit.page = .newsList
    }
}

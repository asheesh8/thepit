import SwiftUI

/// News and sessions on the new Today. Put it inside a `Block`. Tapping it opens the news page.
///
/// It is the session strip, unless big news is less than an hour away. Then the news takes its place.
struct MarketRow: View {
    let day: TradingDay

    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The row follows the clock by itself, so the rest of Today isn't drawn again every time.
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            row(Market(day: day, now: Clock.now))
                .accessibilityIdentifier("market")
        }
    }

    @ViewBuilder
    private func row(_ market: Market) -> some View {
        // The strip's small letters can't grow, so large text gets a sentence instead.
        if market.urgent != nil || textSize.isAccessibilitySize {
            BlockRow(name: "News and sessions", value: market.todayInWords, style: .over, action: openNews)
        } else {
            Button(action: openNews) {
                SessionStrip(market: market)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("News and sessions. \(market.todaySpoken)")
        }
    }

    private func openNews() {
        pit.page = .market
    }
}

/// The one line on the Today page from before the strip. It goes when the new Today arrives.
struct MarketLine: View {
    let text: String

    @Environment(Pit.self) private var pit

    var body: some View {
        Button(action: openNews) {
            Words([.app(text)], size: 19)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        // The 44 points to tap reach into the space around the line, so it takes no more room than its words.
        .padding(.vertical, -10)
        .accessibilityLabel(text)
        .accessibilityHint("Opens today’s news")
        .accessibilityIdentifier("market")
    }

    private func openNews() {
        pit.page = .market
    }
}

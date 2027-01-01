import SwiftUI

/// Big news that is less than an hour away, on the Today page. Tapping it opens News and sessions.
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
        .accessibilityHint("Opens News and sessions")
        .accessibilityIdentifier("market")
    }

    private func openNews() {
        pit.page = .market
    }
}

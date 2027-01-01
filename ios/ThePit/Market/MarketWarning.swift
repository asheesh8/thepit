import SwiftUI

/// One small line in the check-in, only when a big release is still ahead.
struct MarketWarning: View {
    let day: TradingDay

    var body: some View {
        if let warning = Market(day: day, now: Clock.now).warning {
            Text(warning)
                .font(.pitLabel(18))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                // Comes in with the answers, so it isn't there while the last answer is still flying past.
                .modifier(Arrives(part: .tray))
                .accessibilityIdentifier("market warning")
        }
    }
}

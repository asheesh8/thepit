import SwiftUI

/// The call, while the trader looks at something else.
struct CallStrip: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if let call = pit.calls.call, !pit.calls.isOpen {
            Button {
                pit.calls.isOpen = true
            } label: {
                HStack(spacing: 8) {
                    Text(call.stage == .incoming ? "\(call.room.name) is calling" : "On a call with \(call.room.name)")
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Elapsed(stage: call.stage)
                    Text(call.stage == .incoming ? "Open" : "Go back")
                }
                .font(.pitButton(16))
                .padding(.horizontal, 24)
                .frame(minHeight: 44)
                .foregroundStyle(Color.onInk)
                .background(Color.on.ignoresSafeArea(edges: .top))
            }
            .buttonStyle(Pressed())
            .accessibilityIdentifier("call strip")
        }
    }
}

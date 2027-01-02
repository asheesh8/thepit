import SwiftUI

/// Two losses in a row, or wanting my money back: what I signed for that moment, being kept.
struct HoldView: View {
    let hold: Hold
    @Environment(Pit.self) private var pit

    var body: some View {
        if hold.promise == .oneMicro {
            page {
                Words([.mine("One micro.")], size: 92).foregroundStyle(Color.mark)
                Words(why, size: 30).padding(.top, 28)
            } panel: {
                PanelButton(label: "I’ve dropped to one micro", action: endHold).padding(.bottom, 8)
                doneButton
            }
        } else {
            // It goes by the clock, so locking the phone doesn't stop it.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = max(0, Int(hold.until.timeIntervalSince(Clock.now).rounded(.up)))
                if seconds > 0 { walking(seconds) } else { walked }
            }
        }
    }

    private func walking(_ seconds: Int) -> some View {
        page {
            Huge(text: String(format: "%d:%02d", seconds / 60, seconds % 60), largest: 146)
                .foregroundStyle(Color.mark)
                .accessibilityLabel("\(seconds / 60) minutes \(seconds % 60) seconds left")
            Words(why, size: 30).padding(.top, 28)
        } panel: {
            doneButton
        }
    }

    /// Both buttons are the same size, because both are fine choices.
    private var walked: some View {
        page {
            Words([.mine("That’s \(CheckIn.walkMinutes) minutes.")], size: 80)
            if pit.checkIn.signedAt == nil {
                Words([.app("If I trade again, I check in first.")], size: 30).padding(.top, 28)
            }
        } panel: {
            PanelButton(label: "Back to my plan", action: endHold).padding(.bottom, 8)
            doneButton
        }
    }

    /// What to read in the middle, and my plan at the bottom for when I come back.
    private func page<Middle: View, Buttons: View>(
        @ViewBuilder _ middle: () -> Middle,
        @ViewBuilder panel: () -> Buttons
    ) -> some View {
        let middle = middle()
        let buttons = panel()
        return Screen {
            TabTitle(title: pit.day.name) {}
        } content: {
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: 8).frame(maxHeight: pit.calls.pictureOverApp == nil ? 84 : 8)
                        middle
                        Spacer(minLength: 20).leavesRoomForCallPicture()
                        if pit.checkIn.signedAt != nil, let setup = pit.checkIn.waitingFor {
                            Hair()
                            BottomLine(symbol: .plan, name: "My plan", words: setup) { pit.page = .plan }
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(minHeight: area.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        } panel: {
            buttons
        }
    }

    /// Only two losses in a row were signed for. Wanting my money back is the app's own reason to walk.
    private var why: [Phrase] {
        let isMicro = hold.promise == .oneMicro
        guard hold.signed else {
            let reason: Phrase =
                hold.reason == .twoLosses ? .app("Two losses in a row,") : .app("I want my money back,")
            return [reason, .app("and I never checked in."), .mine("I walk away.")]
        }
        switch hold.reason {
        case .twoLosses:
            return [
                .app("Two losses in a row."),
                .mine(isMicro ? "I said I’d drop to one micro." : "I said I’d walk away."),
            ]
        case .moneyBack:
            return [.app("I want my money back."), .mine(isMicro ? "So I drop to one micro." : "So I walk away.")]
        }
    }

    private var doneButton: some View {
        PanelButton(label: "I’m done for today", filled: false) {
            pit.motion.cross()
            pit.ledger.stopForToday(pit.day)
        }
        .padding(.bottom, 4)
    }

    private func endHold() {
        pit.motion.cross()
        pit.ledger.endHold()
    }
}

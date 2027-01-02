import SwiftUI

/// Where the words go. Shown before the trader agrees, and kept in Settings.
struct BossTerms: View {
    private let appName = Bundle.main.appName

    /// The 30 days are Anthropic's promise, not ours. Check its privacy pages again before launch.
    private var whoGetsThem: String {
        "The words go to \(appName)’s server and on to Claude, an AI made by Anthropic, another company. "
            + "It isn’t told who I am. Anthropic says it deletes them within 30 days, with a few exceptions."
    }

    private let whatIsNeverSent =
        "My check-in answers about sleep, mood, arguments and being sober or sick. "
        + "How a day hit me. My accounts and chart pictures."

    var body: some View {
        Block {
            BossText(whoGetsThem, label: "Who gets my words")
            Hair()
            BossText(whatIsNeverSent, label: "What is never sent")
            Hair()
            BossText("What it answers stays on this iPhone. Other traders never see it.", label: "Who sees the answer")
        }
    }
}

/// Settings: what it is, where words go, and the way out.
struct BossSettings: View {
    @Environment(Pit.self) private var pit

    private var title: String {
        pit.boss.hasAgreed ? "Pit Boss reads only when I ask." : "Pit Boss is off."
    }

    var body: some View {
        BossPage(to: "Settings", back: { pit.page = .settings }, title: title) {
            if !pit.boss.hasAgreed {
                Block { BossText("I can ask from any trade or closed day, and agree there first.") }
            }
            BossTerms()
        } panel: {
            if pit.boss.hasAgreed {
                PanelButton(label: "Turn it off and delete its answers", filled: false) { pit.boss.erase() }
                    .padding(.bottom, 8)
            }
        }
    }
}

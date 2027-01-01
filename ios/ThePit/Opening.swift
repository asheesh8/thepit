import SwiftUI

/// Opens the journal once the iPhone lets the app read it.
///
/// iOS can start an app before the iPhone is unlocked for the first time after a restart. Until then the saved
/// entries can't be read and look as if they were never there. An app that carried on would show an empty journal
/// and later save it over the real one, so nothing is read or made until the iPhone is unlocked.
@MainActor
@Observable
final class Opening {
    private(set) var pit: Pit?
    private(set) var isWaiting = false
    @ObservationIgnored private let isUnlocked: @MainActor () -> Bool
    @ObservationIgnored private let make: @MainActor () -> Pit

    init(isUnlocked: @escaping @MainActor () -> Bool, make: @escaping @MainActor () -> Pit) {
        self.isUnlocked = isUnlocked
        self.make = make
    }

    /// Safe to call any number of times: the journal is opened once.
    func open() {
        guard pit == nil else { return }
        guard isUnlocked() else {
            isWaiting = true
            return
        }
        pit = make()
        isWaiting = false
    }
}

/// The app, or a plain page for as long as the journal can't be read.
struct OpeningView: View {
    let opening: Opening
    @Environment(\.scenePhase) private var phase

    private let unlocked = NotificationCenter.default.publisher(
        for: UIApplication.protectedDataDidBecomeAvailableNotification
    )

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            if let pit = opening.pit {
                RootView(pit: pit)
            } else if opening.isWaiting {
                Text("Unlock your iPhone to open your journal.")
                    .font(.pitBold(24))
                    .foregroundStyle(Color.ink)
                    .padding(24)
            }
        }
        .onAppear { opening.open() }
        .onReceive(unlocked) { _ in opening.open() }
        .onChange(of: phase) { _, now in
            if now == .active { opening.open() }
        }
    }
}

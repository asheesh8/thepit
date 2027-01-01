import SwiftUI

@main
@MainActor
struct ThePitApp: App {
    @State private var opening = Opening(
        isUnlocked: { UIApplication.shared.isProtectedDataAvailable },
        make: ThePitApp.make
    )

    var body: some Scene {
        WindowGroup { OpeningView(opening: opening) }
    }

    private static func make() -> Pit {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") { return Samples.pit(arguments) }
        #endif
        return Pit(store: Store(), ledger: Ledger())
    }
}

import SwiftUI

@main
struct ThePitApp: App {
    @State private var pit = ThePitApp.make()

    var body: some Scene {
        WindowGroup { RootView(pit: pit) }
    }

    private static func make() -> Pit {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") { return Samples.pit(arguments) }
        #endif
        return Pit(store: Store(), ledger: Ledger())
    }
}

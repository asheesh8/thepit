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
        let store = Store(), ledger = Ledger()
        let sync = Sync(server: Home.server, secrets: .keychain, store: store, ledger: ledger)
        return Pit(store: store, ledger: ledger, sync: sync, boss: PitBoss(sync: sync, ledger: ledger))
    }
}

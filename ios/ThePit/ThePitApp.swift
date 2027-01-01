import SwiftUI

@main
struct ThePitApp: App {
    @UIApplicationDelegateAdaptor private var phone: PhoneDelegate
    @State private var pit = ThePitApp.make()

    var body: some Scene {
        WindowGroup { RootView(pit: pit).onAppear { phone.attach(pit) } }
    }

    private static func make() -> Pit {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") { return Samples.pit(arguments) }
        #endif
        let store = Store(), ledger = Ledger()
        return Pit(store: store, ledger: ledger, sync: Sync(server: Home.server, secrets: .keychain, store: store, ledger: ledger), tools: .phone)
    }
}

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
        let sync = Sync(server: Home.server, secrets: .keychain, store: store, ledger: ledger)
        var home: FloorHome? = Home.server == nil ? nil : LiveFloor(sync: sync)
        #if DEBUG
        // Until there is a server, a build from Xcode shows the Floor with made-up people.
        if home == nil { home = PretendFloor(ledger: ledger) }
        #endif
        return Pit(store: store, ledger: ledger, sync: sync, floor: Floor(home: home), tools: .phone)
    }
}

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
        if arguments.contains("-morning") { Clock.moveToThisMorning() }
        #endif
        let store = Store(), ledger = Ledger(), playbook = Playbook()
        let sync = Sync(server: Home.server, secrets: .keychain, store: store, ledger: ledger)
        var home: FloorHome? = Home.server == nil ? nil : LiveFloor(sync: sync)
        #if DEBUG
        // Until there is a server, a build from Xcode shows the Floor with made-up people.
        if home == nil { home = PretendFloor(ledger: ledger) }
        #endif
        return Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: playbook,
            floor: Floor(home: home),
            boss: PitBoss(sync: sync, ledger: ledger)
        )
    }
}

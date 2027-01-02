import SwiftUI

@main
@MainActor
struct ThePitApp: App {
    @UIApplicationDelegateAdaptor private var phone: PhoneDelegate
    @Environment(\.scenePhase) private var phase
    // Without a server nobody can call, so the iPhone isn't asked for anything to do with calls.
    @State private var launch = Launch(
        callTools: ServerSettings.server == nil ? nil : Calls.Tools.phone,
        makePit: ThePitApp.makePit
    )

    var body: some Scene {
        WindowGroup {
            if let pit = launch.pit {
                RootView(pit: pit).onAppear { phone.attach(pit) }
            } else {
                // A screen is showing, so the iPhone is unlocked. Only the news of it hasn't come yet.
                Color.paper.ignoresSafeArea().onAppear { launch.buildIfReadable() }
            }
        }
        .onChange(of: phase) {
            // Asked again each time, so one missed notification can't leave the trader on an empty page.
            if phase == .active { launch.buildIfReadable() }
        }
    }

    private static func makePit(callTools: Calls.Tools?) -> Pit {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") { return Samples.pit(arguments) }
        if arguments.contains("-morning") { Clock.moveToThisMorning() }
        #endif
        let store = CheckInStore()
        let ledger = Ledger()
        let playbook = Playbook()
        let sync = Sync(server: ServerSettings.server, secrets: .keychain, store: store, ledger: ledger)
        var floorService: FloorService? = ServerSettings.server == nil ? nil : LiveFloorService(sync: sync)
        #if DEBUG
        // Until there is a server, a build from Xcode shows the Floor with made-up people.
        if floorService == nil { floorService = PretendFloor(ledger: ledger) }
        #endif
        return Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: playbook,
            floor: Floor(service: floorService),
            boss: PitBoss(sync: sync, ledger: ledger),
            tools: callTools
        )
    }
}

import SwiftUI

@main
struct ThePitApp: App {
    @State private var store = ThePitApp.makeStore()
    @State private var checkingIn = true

    var body: some Scene {
        WindowGroup {
            Group {
                if checkingIn {
                    CheckInView(store: store, note: ThePitApp.sampleNote) { checkingIn = false }
                } else {
                    PlaceholderView(checkIn: store.today()) { checkingIn = true }
                        .preferredColorScheme(.light)
                }
            }
        }
    }

    private static var sampleNote: String? {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-yesterday") ? "Don’t touch the first five minutes." : nil
        #else
        nil
        #endif
    }

    private static func makeStore() -> Store {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest") {
            let defaults = UserDefaults(suiteName: "uitest")!
            if !arguments.contains("-keep") { defaults.removePersistentDomain(forName: "uitest") }
            let store = Store(defaults: defaults)
            if arguments.contains("-yesterday") { store.signSampleYesterday() }
            if arguments.contains("-gym") { store.habit = .gym }
            return store
        }
        #endif
        return Store()
    }
}

/// Stands in for the Today screen, which is not designed yet.
private struct PlaceholderView: View {
    let checkIn: CheckIn
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Text("The rest of \(Bundle.main.appName) goes here.").font(.pitLabel(17)).padding(.horizontal, 24).padding(.bottom, 20)
            Button(action: open) {
                Text(checkIn.signedAt != nil ? "Read today’s check-in" : checkIn.sleep == nil ? "Check in" : "Finish checking in")
                    .font(.pitBold(30)).frame(maxWidth: .infinity, minHeight: 84)
            }
            .foregroundStyle(.white)
            .background(Color.pit.ignoresSafeArea(edges: .bottom))
        }
        .foregroundStyle(Color.pit)
        .background(Color.white.ignoresSafeArea())
    }
}

#if DEBUG
private extension Store {
    func signSampleYesterday() {
        var day = TradingDay(.now), date = Date.now
        while day == TradingDay(.now) { date.addTimeInterval(-12 * 3600); day = TradingDay(date) }
        var sample = CheckIn(day: day)
        sample.stop = .init(loss: 300, trades: 2)
        sample.setup = .sweep
        sample.promise = .walkAway
        sample.signedAt = date
        sign(sample)
        remember(Account(name: "Topstep 50K", room: 700))
    }
}
#endif

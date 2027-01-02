import Foundation
import Observation
import UIKit
import UserNotifications

/// What may interrupt the trader. Little by default, and every part has its own switch.
@MainActor @Observable
final class Alerts {
    struct Choices: Codable, Equatable {
        var calls = true
        var messages = true
        var groups = false
        /// Set by this phone for itself, so it works without an account.
        var close = false
    }

    /// What is kept on the phone.
    private struct Saved: Codable {
        var choices = Choices()
        /// The server hasn't heard about the latest choices yet.
        var isUnsent = false
    }

    enum Allowed { case unasked, yes, no }

    private var saved = Saved()
    var choices: Choices { saved.choices }
    private(set) var allowed = Allowed.unasked
    /// False on a build Apple doesn't send notifications to, such as the free install.
    private(set) var reachable = true

    @ObservationIgnored private let sync: Sync
    /// A file and not UserDefaults, which can stay empty in an app that was started on an iPhone nobody had unlocked
    /// since it restarted.
    @ObservationIgnored private let file: SavedFile
    @ObservationIgnored private let center: UNUserNotificationCenter?
    @ObservationIgnored private var addresses: [Address.Kind: String] = [:]
    /// Which account the server knows each address under.
    @ObservationIgnored private var given: [String: UUID] = [:]
    /// Turns the calls' own address on and off.
    @ObservationIgnored var onReach: (Bool) -> Void = { _ in }
    @ObservationIgnored private let unsaid = Keychain(name: "goodbye")
    @ObservationIgnored private var sending: Task<Void, Never>?

    init(sync: Sync, file: URL = Alerts.standardFile, center: UNUserNotificationCenter? = .current()) {
        self.sync = sync
        self.file = SavedFile(file)
        self.center = center
        open()
        sync.onLeaving = { [weak self] server, session in await self?.leave(server, session) }
    }

    nonisolated static var standardFile: URL { .applicationSupportDirectory.appending(path: "alerts.json") }

    private func open() {
        guard let data = file.read() else { return }
        do {
            saved = try JSONDecoder().decode(Saved.self, from: data)
        } catch {
            file.setAside()
        }
    }

    private func save() {
        do {
            try file.write(JSONEncoder().encode(saved))
        } catch {
            // The choice still counts until the app closes, and the switch can be set again. Nothing else is lost.
        }
    }

    /// The trader deletes everything this app knows.
    func erase() {
        saved = Saved()
        file.erase()
        center?.removePendingNotificationRequests(withIdentifiers: Self.reminderNames)
    }

    func look() async {
        if file.isLocked { open() }
        guard let center else { return }
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: allowed = .unasked
        case .denied: allowed = .no
        default: allowed = .yes
        }
        if allowed == .yes, sync.isOn { UIApplication.shared.registerForRemoteNotifications() }
        share()
    }

    func ask() async {
        _ = try? await center?.requestAuthorization(options: [.alert, .sound])
        await look()
    }

    func set(_ change: (inout Choices) -> Void) {
        change(&saved.choices)
        saved.isUnsent = true
        save()
        share()
    }

    // MARK: Where this phone is reached

    func address(_ kind: Address.Kind, _ token: Data?) {
        if kind == .alert { reachable = token != nil }
        addresses[kind] = token.map { $0.map { String(format: "%02x", $0) }.joined() }
        share()
    }

    /// Someone signed in or out. Signed out, this phone isn't reachable at all.
    func account() {
        onReach(sync.isOn)
        if !sync.isOn { UIApplication.shared.unregisterForRemoteNotifications() }
        Task { await look() }
    }

    /// Tells the server what changed, and keeps trying at each opening until it knows.
    func share() {
        guard let server = sync.server else { return }
        let before = sending
        sending = Task {
            await before?.value
            // First, or it would undo what comes after it.
            if let goodbye: Goodbye = unsaid.read() {
                let left = await goodbye.said(to: server)
                unsaid.write(left)
                if left != nil { return }
            }
            guard sync.isOn, let me = sync.session?.user else { return }
            do {
                for (kind, token) in addresses where given[token] != me {
                    try await sync.asking { try await $0.register(Address(kind: kind, token: token), $1) }
                    given[token] = me
                }
                if saved.isUnsent {
                    let now = choices
                    try await sync.asking {
                        try await $0.allow(calls: now.calls, messages: now.messages, groups: now.groups, $1)
                    }
                    if now == choices {
                        saved.isUnsent = false
                        save()
                    }
                }
            } catch {}
        }
    }

    /// A phone that signed out must stop ringing for that account.
    private func leave(_ server: Server, _ session: Server.Session) async {
        unsaid.write(Goodbye(session: session, addresses: Array(Set(addresses.values).union(given.keys))))
        addresses = [:]
        given = [:]
        UIApplication.shared.unregisterForRemoteNotifications()
        share()
        await sending?.value
    }

    // MARK: The reminder

    private static let reminderNames = (0..<5).map { "close-\($0)" }

    /// One reminder after the close of each of the next five sessions, and none for a day that's already closed.
    func plan(today: TradingDay, closed: Bool) {
        // While the choices can't be read, the reminders already planned stay.
        guard let center, !file.isLocked else { return }
        center.removePendingNotificationRequests(withIdentifiers: Self.reminderNames)
        guard choices.close else { return }
        for (i, at) in Self.reminders(from: today, closed: closed, now: Clock.now).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Close the day"
            content.body = "Did I keep my limits? It takes a minute."
            content.sound = .default
            content.userInfo = ["page": "close"]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            center.add(
                UNNotificationRequest(
                    identifier: "close-\(i)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                )
            )
        }
    }

    /// 4:15 in the afternoon in New York, when the stock market has closed.
    nonisolated static func reminders(from today: TradingDay, closed: Bool, now: Date) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var found: [Date] = []
        var day = today
        for i in 0..<12 where found.count < 5 {
            defer { day = TradingDay(day.middle.addingTimeInterval(86_400)) }
            if i == 0, closed { continue }
            guard !calendar.isDateInWeekend(day.middle),
                let at = calendar.date(bySettingHour: 16, minute: 15, second: 0, of: day.middle), at > now,
                found.last.map({ at > $0 }) ?? true
            else { continue }
            found.append(at)
        }
        return found
    }
}

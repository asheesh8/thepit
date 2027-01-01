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

    enum Allowed { case unasked, yes, no }

    private(set) var choices: Choices
    private(set) var allowed = Allowed.unasked
    /// False on a build Apple doesn't send notifications to, such as the free install.
    private(set) var reachable = true

    @ObservationIgnored private let sync: Sync
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center: UNUserNotificationCenter?
    @ObservationIgnored private var addresses: [Address.Kind: String] = [:]
    /// Which account the server knows each address under.
    @ObservationIgnored private var given: [String: UUID] = [:]
    /// Turns the calls' own address on and off.
    @ObservationIgnored var onReach: (Bool) -> Void = { _ in }
    @ObservationIgnored private let unsaid = Keychain(name: "goodbye")
    @ObservationIgnored private var sending: Task<Void, Never>?

    init(sync: Sync, defaults: UserDefaults = .standard, center: UNUserNotificationCenter? = .current()) {
        self.sync = sync; self.defaults = defaults; self.center = center
        choices = (defaults.data(forKey: "alerts")).flatMap { try? JSONDecoder().decode(Choices.self, from: $0) } ?? Choices()
        sync.onLeaving = { [weak self] server, session in await self?.leave(server, session) }
    }

    func look() async {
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
        change(&choices)
        defaults.set(try? JSONEncoder().encode(choices), forKey: "alerts")
        defaults.set(true, forKey: "alerts.unsent")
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
                if defaults.bool(forKey: "alerts.unsent") {
                    let now = choices
                    try await sync.asking { try await $0.allow(calls: now.calls, messages: now.messages, groups: now.groups, $1) }
                    if now == choices { defaults.removeObject(forKey: "alerts.unsent") }
                }
            } catch {}
        }
    }

    /// A phone that signed out must stop ringing for that account.
    private func leave(_ server: Server, _ session: Server.Session) async {
        unsaid.write(Goodbye(session: session, addresses: Array(Set(addresses.values).union(given.keys))))
        addresses = [:]; given = [:]
        UIApplication.shared.unregisterForRemoteNotifications()
        share()
        await sending?.value
    }

    // MARK: The reminder

    /// One reminder after the close of each of the next five sessions, and none for a day that's already closed.
    func plan(today: TradingDay, closed: Bool) {
        guard let center else { return }
        center.removePendingNotificationRequests(withIdentifiers: (0..<5).map { "close-\($0)" })
        guard choices.close else { return }
        for (i, at) in Self.reminders(from: today, closed: closed, now: Clock.now).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Close the day"
            content.body = "Did I keep my limits? It takes a minute."
            content.sound = .default
            content.userInfo = ["page": "close"]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            center.add(UNNotificationRequest(identifier: "close-\(i)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// 4:15 in the afternoon in New York, when the stock market has closed.
    nonisolated static func reminders(from today: TradingDay, closed: Bool, now: Date) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var found: [Date] = [], day = today
        for i in 0..<12 where found.count < 5 {
            defer { day = TradingDay(day.middle.addingTimeInterval(86_400)) }
            if i == 0, closed { continue }
            guard !calendar.isDateInWeekend(day.middle), let at = calendar.date(bySettingHour: 16, minute: 15, second: 0, of: day.middle), at > now,
                  found.last.map({ at > $0 }) ?? true else { continue }
            found.append(at)
        }
        return found
    }
}

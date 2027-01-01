import Foundation
import Observation

/// Keeps check-ins on this iPhone. Nothing is sent to ThePit's database yet.
@Observable
final class Store {
    private struct Saved: Codable {
        var draft: CheckIn?
        var last: CheckIn?
        var accounts: [Account] = []
    }

    private static let key = "check-in"
    private let defaults: UserDefaults
    private var saved: Saved { didSet { defaults.set(try? JSONEncoder().encode(saved), forKey: Self.key) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    /// Today's check-in. An unfinished one from an earlier trading day is dropped.
    func today(_ day: TradingDay = TradingDay()) -> CheckIn {
        if let draft = saved.draft, draft.day == day { return draft }
        if let last = saved.last, last.day == day { return last }
        return CheckIn(day: day, entryMinutes: saved.last?.entryMinutes ?? 5)
    }

    /// The last signed check-in from before `day`.
    func previous(to day: TradingDay) -> CheckIn? { saved.last.flatMap { $0.day == day ? nil : $0 } }

    var accounts: [Account] { saved.accounts }

    func keep(_ checkIn: CheckIn) {
        saved.draft = checkIn
        if let account = checkIn.account { remember(account) }
    }

    func sign(_ checkIn: CheckIn) {
        saved.last = checkIn
        saved.draft = nil
    }

    /// Most recently used first.
    func remember(_ account: Account) {
        saved.accounts = [account] + saved.accounts.filter { $0.name != account.name }
    }
}

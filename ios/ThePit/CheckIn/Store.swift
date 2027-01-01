import Foundation
import Observation

/// Keeps check-ins on this iPhone. They are only sent to ThePit if the trader turns that on.
@Observable
final class Store {
    private struct Saved: Codable {
        var draft: CheckIn?
        var signed: [CheckIn] = []
        var accounts: [Account] = []
        var habit: Habit?
        /// Missing from check-ins saved before it existed.
        var why: String?
    }

    private static let key = "check-in"
    private let defaults: UserDefaults
    private var saved: Saved { didSet { defaults.set(try? JSONEncoder().encode(saved), forKey: Self.key) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.key)
        if let data, let read = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = read
        } else {
            saved = Saved()
            // Never write over check-ins this version cannot read.
            if let data { defaults.set(data, forKey: "\(Self.key)-unread-\(Int(Date.now.timeIntervalSince1970))") }
        }
    }

    /// Today's check-in. An unfinished one from an earlier trading day is dropped.
    func today(_ day: TradingDay = TradingDay()) -> CheckIn {
        if let draft = saved.draft, draft.day == day { return draft }
        if let last = saved.signed.last, last.day == day { return last }
        return CheckIn(day: day, habit: saved.habit, entryMinutes: saved.signed.last?.entryMinutes ?? 5)
    }

    /// The last signed check-in from before `day`.
    func previous(to day: TradingDay) -> CheckIn? { saved.signed.last { $0.day != day } }

    /// The last signed check-in before `day` with a trade planned, for filling in yesterday's answers.
    func previousPlan(to day: TradingDay) -> CheckIn? { saved.signed.last { $0.day != day && !$0.notTrading } }

    /// The habit to ask about, chosen in preferences. Changing it also changes today's unfinished check-in.
    var habit: Habit? {
        get { saved.habit }
        set {
            saved.habit = newValue
            if saved.draft?.habit != newValue {
                saved.draft?.habit = newValue
                saved.draft?.habitAnswer = nil
            }
        }
    }

    /// Why they do this, in their own words. Shown before they sign, and nowhere else unless they put it on their page.
    var why: String? {
        get { saved.why }
        set { saved.why = newValue }
    }

    /// Every signed check-in, oldest first.
    var signed: [CheckIn] { saved.signed }

    var accounts: [Account] { saved.accounts }

    func keep(_ checkIn: CheckIn) {
        saved.draft = checkIn
        if let account = checkIn.account { remember(account) }
    }

    func sign(_ checkIn: CheckIn) {
        saved.signed.removeAll { $0.day == checkIn.day }
        saved.signed.append(checkIn)
        saved.draft = nil
    }

    /// Signed check-ins from the trader's other phone. Nil takes one out.
    func take(_ pieces: [Journal.Key: String?]) {
        let checkIns = pieces.filter { $0.key.kind == .checkin }
        guard !checkIns.isEmpty else { return }
        var next = saved
        for (piece, text) in checkIns {
            next.signed.removeAll { $0.day.key == piece.key }
            guard let checkIn: CheckIn = text.flatMap({ Journal.read($0) }) else { continue }
            next.signed.append(checkIn)
            if next.draft?.day == checkIn.day { next.draft = nil }
        }
        next.signed.sort { $0.day < $1.day }
        saved = next
    }

    /// Most recently used first.
    func remember(_ account: Account) {
        saved.accounts = [account] + saved.accounts.filter { $0.name != account.name }
    }

    /// Today's check-in keeps pointing at an account that got a new name.
    func rename(account old: String, to new: String) {
        if saved.draft?.account?.name == old { saved.draft?.account?.name = new }
        for i in saved.signed.indices where saved.signed[i].account?.name == old { saved.signed[i].account?.name = new }
        for i in saved.accounts.indices where saved.accounts[i].name == old { saved.accounts[i].name = new }
    }

    /// The accounts screen is the owner of this list; the check-in only reads it.
    func replace(accounts: [Account]) { saved.accounts = accounts }

    func erase() {
        saved = Saved()
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.key) { defaults.removeObject(forKey: key) }
    }
}

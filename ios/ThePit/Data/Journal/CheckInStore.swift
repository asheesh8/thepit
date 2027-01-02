import Foundation
import Observation

/// Keeps check-ins on this iPhone. They are only sent to ThePit if the trader turns that on.
@MainActor @Observable
final class CheckInStore {
    private struct Saved: Codable {
        var draft: CheckIn?
        var signed: [CheckIn] = []
        var accounts: [Account] = []
        var habit: Habit?
        /// Missing from check-ins saved before it existed.
        var why: String?
    }

    /// Where check-ins were kept before they had a file. The value stays there, so an older version still finds it.
    private static let oldKey = "check-in"
    /// The old value as it was when it was last brought over, so the same one isn't brought twice.
    private static let broughtKey = "check-in-brought"

    private let file: SavedFile
    private let defaults: UserDefaults
    private var saved: Saved { didSet { save() } }
    /// The last change did not reach the phone's storage.
    private(set) var saveFailed = false

    /// The check-ins are there but couldn't be opened, so what this holds is not all there is.
    var isLocked: Bool { file.isLocked }

    nonisolated static var home: URL { URL.applicationSupportDirectory.appending(path: "check-ins.json") }

    init(file: URL = CheckInStore.home, defaults: UserDefaults = .standard, build: String = Ledger.appBuild) {
        let file = SavedFile(file)
        self.file = file
        self.defaults = defaults
        saved = Self.read(file, build: build)
        bringOldCheckIns()
    }

    private static func read(_ file: SavedFile, build: String) -> Saved {
        guard let data = file.read() else { return Saved() }
        file.keepCopy(before: build)
        do {
            return try JSONDecoder().decode(Saved.self, from: data)
        } catch {
            // Never write over check-ins this version cannot read.
            file.setAside()
            return Saved()
        }
    }

    /// Check-ins used to be kept in `UserDefaults`. On iOS 17 that can look empty in an app that was started before
    /// the iPhone was unlocked, so this looks again at every launch and takes nothing there to mean nothing.
    private func bringOldCheckIns() {
        guard !file.isLocked, let data = defaults.data(forKey: Self.oldKey) else { return }
        guard data != defaults.data(forKey: Self.broughtKey) else { return }
        // One this version can't read stays where it is. A later version may understand it.
        guard let old = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        saved = Self.join(saved, old: old)
        guard !saveFailed else { return }
        defaults.set(data, forKey: Self.broughtKey)
    }

    /// What the file already has always wins. The old value only fills in what is missing.
    private static func join(_ current: Saved, old: Saved) -> Saved {
        var joined = current
        let signedDays = Set(current.signed.map(\.day))
        joined.signed += old.signed.filter { !signedDays.contains($0.day) }
        joined.signed.sort { $0.day < $1.day }
        if joined.draft == nil, let draft = old.draft, !signedDays.contains(draft.day) {
            joined.draft = draft
        }
        if joined.accounts.isEmpty { joined.accounts = old.accounts }
        if joined.habit == nil { joined.habit = old.habit }
        return joined
    }

    func save() {
        do {
            try file.write(JSONEncoder().encode(saved))
            saveFailed = false
        } catch {
            saveFailed = true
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
    func apply(_ pieces: [SyncedItems.Key: String?]) {
        let checkIns = pieces.filter { $0.key.kind == .checkin }
        guard !checkIns.isEmpty else { return }
        var next = saved
        for (piece, text) in checkIns {
            next.signed.removeAll { $0.day.key == piece.key }
            guard let checkIn: CheckIn = text.flatMap({ SyncedItems.read($0) }) else { continue }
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
        file.erase()
        saveFailed = false
        // Also the old value and every copy of it.
        let keys = defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix(Self.oldKey) }
        for key in keys + [Self.oldKey, Self.broughtKey] {
            defaults.removeObject(forKey: key)
        }
    }
}

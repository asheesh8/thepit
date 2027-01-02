import Foundation
import Observation

/// What others did about me, and how much of it I haven't seen. The mark at the top of each tab looks here.
@MainActor @Observable
final class NoticeBook {
    private(set) var notices: [Notice]?
    private(set) var failed = false
    /// When I last looked, so what came after it is new.
    private(set) var seen = 0.0

    @ObservationIgnored private let sync: Sync
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var user: UUID?

    init(sync: Sync, defaults: UserDefaults = .standard) {
        self.sync = sync
        self.defaults = defaults
    }

    /// Everything after `since` is new. The page keeps the moment it opened, so nothing moves while reading.
    func new(since: Double? = nil) -> [Notice] {
        (notices ?? []).filter { $0.at.timeIntervalSince1970 > since ?? seen }
    }

    /// Each account on this iPhone has looked at its own moment.
    private func open() {
        guard user != sync.session?.user else { return }
        user = sync.session?.user
        notices = nil
        failed = false
        seen = user.map { defaults.double(forKey: "notices.seen.\($0.key)") } ?? 0
    }

    func load() async {
        open()
        guard sync.isOn, let asked = user else { return }
        do {
            let found = try await sync.asking { try await $0.notices($1) }
            guard asked == sync.session?.user else { return }
            notices = found
            failed = false
        } catch { if asked == sync.session?.user { failed = notices == nil } }
    }

    /// I'm looking at them now.
    func look() {
        guard let user, let newest = notices?.first?.at.timeIntervalSince1970, newest > seen else { return }
        seen = newest
        defaults.set(newest, forKey: "notices.seen.\(user.key)")
    }
}

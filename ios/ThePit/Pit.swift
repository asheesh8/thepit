import SwiftUI

/// Where the trader is, and what the app knows. One per app.
@MainActor @Observable
final class Pit {
    let store: CheckInStore
    let ledger: Ledger
    let sync: Sync
    let calls: Calls
    let screenShare: ScreenShare
    let window = PictureWindow()
    let alerts: Alerts
    let notices: NoticeBook
    let boss: PitBoss
    let playbook: Playbook
    let floor: Floor
    @ObservationIgnored let motion = Motion()
    var tab = Tab.today { didSet { floor.tabName = tabName } }
    /// What Journal is open at. It stays there while other tabs are looked at.
    var journal = JournalPart.trades { didSet { floor.tabName = tabName } }
    var page = Page.tabs {
        willSet {
            guard newValue != page else { return }
            waysBack.leave(page, for: newValue)
            motion.cross()
        }
    }
    private(set) var waysBack = WaysBack()
    var day = TradingDay()
    /// Which trades the Journal shows.
    var tradeFilter = TradeFilter()
    /// The earlier week being read, and a day of the earlier month being looked at, both under Days.
    var earlier: TradingDay?
    var earlierMonth: TradingDay?

    init(
        store: CheckInStore,
        ledger: Ledger,
        sync: Sync,
        playbook: Playbook,
        floor: Floor,
        boss: PitBoss,
        tools: Calls.Tools? = nil,
        alertsFile: URL = Alerts.standardFile,
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.ledger = ledger
        self.sync = sync
        self.playbook = playbook
        sync.companions = [playbook]
        self.floor = floor
        self.boss = boss
        calls = Calls(sync: sync, tools: tools)
        screenShare = ScreenShare(calls: calls)
        alerts = Alerts(sync: sync, file: alertsFile)
        notices = NoticeBook(sync: sync, defaults: defaults)
        // Here and not on a screen: a phone woken by a call shows none.
        calls.startListening(alerts: alerts, isSignedIn: sync.isOn)
        floor.tabName = tabName
        refresh()
        if case .notCheckedIn = state.page { openCheckIn() }
    }

    var checkIn: CheckIn { store.today(day) }
    var state: DayState { DayState(checkIn: checkIn, book: ledger.book, day: day) }

    func checkIn(on day: TradingDay) -> CheckIn? { store.signed.last { $0.day == day } }

    /// Whether a day has anything to read back.
    func hasWriting(on day: TradingDay) -> Bool {
        ledger.closing(day) != nil || checkIn(on: day) != nil || !ledger.trades(on: day).isEmpty
    }

    /// The day may have changed while the app was asleep.
    func refresh() {
        let now = TradingDay()
        if now != day {
            day = now
            show(.today)
        }
        ledger.open(day)
        boss.openIfLocked()
    }

    /// Keeps the reminder to close the day in step with the day.
    func remind() { alerts.plan(today: day, closed: ledger.closing(day) != nil) }

    /// A notification about a chat was tapped.
    func openRoom(_ id: UUID) {
        guard floor.service != nil else { return }
        show(.chats)
        floor.path = [.init(.chat(id))]
    }

    func openCheckIn() {
        store.replace(
            accounts: ledger.rooms(on: day, last: checkIn.account?.name ?? store.previousPlan(to: day)?.account?.name)
        )
        page = .checkIn
    }

    func leaveCheckIn() {
        if let account = checkIn.account { ledger.useRoomFromCheckIn(account) }
        show(.today)
    }

    /// The tabs to offer. Floor and Chats need a server, so without one they aren't there.
    var tabs: [Tab] { Tab.allCases.filter { ($0 != .floor && $0 != .chats) || floor.service != nil } }
    /// What the page under an opened one is called, for its way back.
    var under: String {
        // Settings can open from my page, and goes back to it.
        floor.path.isEmpty ? tabName : floor.under(nil)
    }

    private var tabName: String { tab == .journal ? journal.rawValue : tab.rawValue }

    /// My own page, over the tab I'm on.
    func openMyPage() {
        page = .tabs
        // Only the Floor and Chats say where their panel is, so over another tab nothing should slide from there.
        if tab != .floor && tab != .chats { floor.panel = 0 }
        floor.open(.me)
    }

    /// What a page is called on the way back to it.
    func name(of page: Page) -> String {
        switch page {
        case .thisWeek: "Week"
        case .dayTrades(let day): ledger.trades(on: day).count.of("trade")
        case .playbook: "Trades and tests"
        default: under
        }
    }

    func show(_ tab: Tab) {
        self.tab = tab
        page = .tabs
        // The tabs share one path of opened pages, so each starts at its own first page.
        floor.path = []
        earlier = nil
        earlierMonth = nil
    }
    func show(_ part: JournalPart) {
        journal = part
        show(.journal)
    }

    func showEveryTrade() {
        tradeFilter = TradeFilter()
        show(.trades)
    }

    /// A day that was traded or checked in and never closed: today, or the trading day before.
    var unclosed: TradingDay? {
        [day.previous, day].last { day in
            ledger.closing(day) == nil && (checkIn(on: day) != nil || !ledger.trades(on: day).isEmpty)
        }
    }

    func saveAgain() {
        if ledger.saveFailed { ledger.save() }
        if store.saveFailed { store.save() }
    }

    func erase() {
        ledger.erase()
        boss.erase()
        store.erase()
        playbook.erase()
        alerts.erase()
        tradeFilter = TradeFilter()
        show(.today)
    }
}

import SwiftUI
import WebRTC

/// The names at the bottom, left to right.
enum Tab: String, CaseIterable { case today = "Today", journal = "Journal", accounts = "Accounts", floor = "Floor", chats = "Chats" }
/// The names under Journal. Each is a page of its own.
enum JournalPart: String, CaseIterable { case trades = "Trades", days = "Days", strategies = "Strategies" }

enum Page: Equatable {
    case tabs, checkIn
    case log(LogView.Kind?)
    case trade(UUID)
    case close(TradingDay)
    case week(TradingDay), day(TradingDay)
    case account(UUID), addAccount, balance(UUID), rules(UUID)
    case money, entry(Money.Kind)
    case playbook(PlaybookPage)
    case settings, habit, learn, about, sync, pinned
    case websiteTrade(UUID)
    case notices
    /// What may interrupt me, opened from Notices or from Settings.
    case alerts(fromNotices: Bool)
}

/// Where the trader is, and what the app knows. One per app.
@MainActor @Observable
final class Pit {
    let store: Store
    let ledger: Ledger
    let sync: Sync
    let calls: Calls
    let screenShare: ScreenShare
    let window = PictureWindow()
    let alerts: Alerts
    let notices: NoticeBook
    let playbook: Playbook
    let floor: Floor
    @ObservationIgnored let motion = Motion()
    /// What Today last said they can still lose, so the next number can count from it.
    @ObservationIgnored var shown: Int?
    var tab = Tab.today
    /// What Journal is open at. It stays there while other tabs are looked at.
    var journal = JournalPart.trades
    var page = Page.tabs {
        willSet {
            guard newValue != page else { return }
            if newValue == .sync { beforeAccount = page }
            motion.cross()
        }
    }
    /// The account page opens from Settings and from an empty journal, and goes back to either.
    private(set) var beforeAccount = Page.settings
    var day = TradingDay()
    /// The earlier week being read in Review.
    var earlier: TradingDay?

    init(
        store: Store,
        ledger: Ledger,
        sync: Sync,
        playbook: Playbook,
        floor: Floor,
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
        calls = Calls(sync: sync, tools: tools)
        screenShare = ScreenShare(calls: calls)
        alerts = Alerts(sync: sync, file: alertsFile)
        notices = NoticeBook(sync: sync, defaults: defaults)
        // Here and not on a screen: a phone woken by a call shows none.
        calls.startListening(alerts: alerts, isSignedIn: sync.isOn)
        refresh()
        if case .notCheckedIn = state.page { openCheckIn() }
    }

    var checkIn: CheckIn { store.today(day) }
    var state: DayState { DayState(checkIn: checkIn, ledger: ledger, day: day) }

    func checkIn(on day: TradingDay) -> CheckIn? { store.signed.last { $0.day == day } }

    /// The day may have changed while the app was asleep.
    func refresh() {
        let now = TradingDay()
        if now != day { day = now; page = .tabs; tab = .today }
        ledger.open(day)
    }

    /// Keeps the reminder to close the day in step with the day.
    func remind() { alerts.plan(today: day, closed: ledger.closing(day) != nil) }

    /// A notification about a chat was tapped.
    func openRoom(_ id: UUID) {
        guard floor.home != nil else { return }
        show(.chats)
        floor.path = [.init(.chat(id))]
    }

    func openCheckIn() {
        store.replace(accounts: ledger.rooms(on: day, last: checkIn.account?.name ?? store.previousPlan(to: day)?.account?.name))
        page = .checkIn
    }

    func leaveCheckIn() {
        if let account = checkIn.account { ledger.take(account) }
        show(.today)
    }

    /// The tabs to offer. Floor and Chats need a server, so without one they aren't there.
    @MainActor var tabs: [Tab] { Tab.allCases.filter { ($0 != .floor && $0 != .chats) || floor.home != nil } }
    /// What the page under an opened one is called, for its way back.
    var under: String { tab == .journal ? journal.rawValue : tab.rawValue }

    func show(_ tab: Tab) { self.tab = tab; page = .tabs; earlier = nil }
    func show(_ part: JournalPart) { journal = part; show(.journal) }

    /// A day that was traded or checked in and never closed: today, or the trading day before.
    var unclosed: TradingDay? {
        [day.previous, day].last { day in
            ledger.closing(day) == nil && (checkIn(on: day) != nil || !ledger.trades(on: day).isEmpty)
        }
    }

    func erase() {
        ledger.erase()
        store.erase()
        playbook.erase()
        alerts.erase()
        show(.today)
    }
}

struct RootView: View {
    let pit: Pit
    @Environment(\.scenePhase) private var phase

    /// What someone on the call is showing, a shared screen first.
    private var theirs: RTCVideoTrack? {
        let seen = (pit.calls.sound as? Media)?.pictures ?? []
        return (seen.first(where: \.isScreen) ?? seen.first)?.track
    }

    var body: some View {
        Group {
            switch pit.page {
            case .tabs:
                switch pit.tab {
                case .today: TodayView()
                case .journal:
                    switch pit.journal {
                    case .trades: LogListView()
                    case .days: ReviewView()
                    case .strategies: StrategiesView()
                    }
                case .accounts: AccountsView()
                case .floor: FloorView()
                case .chats: FloorView(chats: true)
                }
            case .checkIn: CheckInView(store: pit.store, note: pit.ledger.noteForToday(pit.day)?.note, strategies: pit.playbook.picks(pit.store.signed), leave: pit.leaveCheckIn)
            case .log(let kind): LogView(kind: kind)
            case .trade(let id): TradeView(id: id)
            case .close(let day): CloseView(day: day, count: pit.ledger.trades(on: day).count, goal: pit.ledger.noteForToday(day)?.note,
                                                 written: pit.ledger.book.reopened.flatMap { $0.day == day ? $0.note : nil } ?? "")
            case .week(let week): WeekView(week: week)
            case .day(let day): DayView(day: day)
            case .account(let id): AccountView(id: id)
            case .addAccount: AddAccountView()
            case .balance(let id): BalanceView(id: id)
            case .rules(let id): RulesView(id: id)
            case .money: MoneyView()
            case .entry(let kind): EntryView(kind: kind)
            case .playbook(let page): PlaybookView(page: page)
            case .settings: SettingsView()
            case .habit: HabitView()
            case .learn: LearnView()
            case .about: AboutView()
            case .sync: SyncView()
            case .notices: NoticesView()
            case .alerts(let fromNotices): AlertsView(fromNotices: fromNotices)
            case .pinned: PinnedView()
            case .websiteTrade(let id): WebsiteTradeView(id: id)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { CallStrip() }
        .overlay { MotionLayer(motion: pit.motion).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true) }
        .background { PictureAnchor(window: pit.window, track: theirs, away: phase != .active) }
        .overlay(alignment: .bottomTrailing) { CallPicture() }
        .overlay { if pit.calls.isOpen { CallView() } }
        .environment(pit)
        .environment(pit.motion)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onChange(of: phase) { _, now in
            if now == .active { pit.refresh(); pit.remind(); pit.calls.listen(); Task { await pit.alerts.look(); await pit.notices.load() } }
            // On the way out too, in case something was just written.
            if now != .inactive { pit.sync.soon(after: 0) }
        }
        .onChange(of: pit.ledger.book) { pit.sync.soon(); pit.remind() }
        .onChange(of: pit.sync.session?.user) { pit.calls.listen(); pit.alerts.account(); Task { await pit.notices.load() } }
        .onChange(of: pit.playbook.book) { pit.sync.soon() }
        .onChange(of: pit.store.signed) { pit.sync.soon() }
    }
}

/// The tabs, as words at the bottom of the panel.
struct TabWords: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let tabs = pit.tabs
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                let here = pit.tab == tab
                Button { if tab == .floor || tab == .chats { pit.floor.path = [] }; pit.show(tab) } label: {
                    Text(tab.rawValue)
                        .font(here ? .pitBold(18) : .custom(PitFont.medium, fixedSize: 18))
                        .fixedSize()
                        .padding(.bottom, 3)
                        .overlay(alignment: .bottom) { if here { Color.panelMark.frame(height: 3) } }
                        .overlay(alignment: .topTrailing) {
                            if tab == .chats, !here, pit.floor.hasNewChats { Color.mark.frame(width: 8, height: 8).offset(x: 9, y: 2).accessibilityHidden(true) }
                        }
                        .frame(minWidth: 44, minHeight: 50, alignment: tab == tabs.first ? .leading : tab == tabs.last ? .trailing : .center)
                        .contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityAddTraits(here ? .isSelected : [])
                .accessibilityIdentifier("tab \(tab.rawValue)")
                if tab != tabs.last { Spacer(minLength: 0) }
            }
        }
    }
}

/// The top of a tab: its name, and the way to my own page from anywhere.
struct TabTitle<Extra: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var extra: Extra
    @Environment(Pit.self) private var pit

    var body: some View {
        TitleBar(title: title, note: note) {
            extra.font(.pitLabel(15)).foregroundStyle(Color.soft).lineLimit(1)
            NoticesBell()
            Button { pit.page = .settings } label: {
                Image(systemName: "person").font(.system(size: 16, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("Settings")
        }
        .modifier(Arrives(part: .bar))
    }
}

/// The top of Journal, with the names of its three pages under it.
struct JournalTitle: View {
    var note: String?
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(spacing: 0) {
            TabTitle(title: "Journal", note: note) {}
            HStack(spacing: 24) {
                ForEach(JournalPart.allCases, id: \.self) { part in
                    let here = pit.journal == part
                    Button { pit.show(part) } label: {
                        Text(part.rawValue)
                            .font(here ? .pitBold(18) : .custom(PitFont.medium, fixedSize: 18))
                            .fixedSize()
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) { if here { Color.mark.frame(height: 3) } }
                            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed())
                    .accessibilityAddTraits(here ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 24)
            .modifier(Arrives(part: .bar))
        }
    }
}

struct StrategiesView: View {
    var body: some View {
        Screen { JournalTitle() } content: { StrategyList() } panel: { WriteAStrategy() }
    }
}

/// The page, the panel, the tabs.
struct Screen<Top: View, Content: View, Panel: View>: View {
    @ViewBuilder var top: Top
    @ViewBuilder var content: Content
    @ViewBuilder var panel: Panel
    @Environment(Pit.self) private var pit

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                top
                if pit.ledger.saveFailed {
                    Button { pit.ledger.save() } label: {
                        Text("This iPhone is full or locked, so the last thing you wrote isn’t saved. Tap to try again.")
                            .font(.pitLabel(16)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 12)
                    }
                    .foregroundStyle(Color.panelInk).background(Color.panel).modifier(Marked(on: true))
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(Arrives(part: .page))
                Tray {
                    panel
                    TabWords()
                }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }
}

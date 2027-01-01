import SwiftUI
import WebRTC

enum Tab: String, CaseIterable { case today = "Today", log = "Log", accounts = "Accounts", review = "Review", floor = "Floor" }

enum Page: Equatable {
    case tabs, checkIn
    case log(LogView.Kind?)
    case trade(UUID)
    case close(TradingDay)
    case week(TradingDay), day(TradingDay)
    case account(UUID), addAccount, balance(UUID), rules(UUID)
    case money, entry(Money.Kind)
    case settings, habit, learn, about, sync
    case notices, alerts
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
    let floor: Floor
    @ObservationIgnored let motion = Motion()
    /// What Today last said they can still lose, so the next number can count from it.
    @ObservationIgnored var shown: Int?
    var tab = Tab.today
    var page = Page.tabs { willSet { if newValue != page { motion.cross() } } }
    var day = TradingDay()
    /// The earlier week being read in Review.
    var earlier: TradingDay?

    init(store: Store, ledger: Ledger, sync: Sync, floor: Floor, tools: Calls.Tools? = nil, defaults: UserDefaults = .standard) {
        self.store = store
        self.ledger = ledger
        self.sync = sync
        self.floor = floor
        calls = Calls(sync: sync, tools: tools)
        screenShare = ScreenShare(calls: calls)
        alerts = Alerts(sync: sync, defaults: defaults)
        notices = NoticeBook(sync: sync, defaults: defaults)
        if let bell = tools?.bell as? PhoneBell {
            bell.onAddress = { [alerts] in alerts.address(.call, $0) }
            alerts.onReach = { bell.reach($0) }
            bell.reach(sync.isOn)
        }
        // Here and not on a screen: a phone woken by a call shows none.
        calls.listen()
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
        show(.floor)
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

    func show(_ tab: Tab) { self.tab = tab; page = .tabs; earlier = nil }

    /// A day that was traded or checked in and never closed: today, or the trading day before.
    var unclosed: TradingDay? {
        [day.previous, day].last { day in
            ledger.closing(day) == nil && (checkIn(on: day) != nil || !ledger.trades(on: day).isEmpty)
        }
    }

    /// The whole page is red, so the clock and battery turn white.
    var red: Bool {
        guard page == .tabs, tab == .today else { return page == .checkIn && checkIn.signedAt != nil }
        switch state.page {
        case .hold: return true
        case .stopped(let why): return why.isRed
        default: return false
        }
    }

    func erase() {
        ledger.erase()
        store.erase()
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
                case .log: LogListView()
                case .accounts: AccountsView()
                case .review: ReviewView()
                case .floor: FloorView()
                }
            case .checkIn: CheckInView(store: pit.store, note: pit.ledger.noteForToday(pit.day)?.note, leave: pit.leaveCheckIn)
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
            case .settings: SettingsView()
            case .habit: HabitView()
            case .learn: LearnView()
            case .about: AboutView()
            case .sync: SyncView()
            case .notices: NoticesView()
            case .alerts: AlertsView()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { CallStrip() }
        .overlay { MotionLayer(motion: pit.motion) }
        .background { PictureAnchor(window: pit.window, track: theirs, away: phase != .active) }
        .overlay(alignment: .bottomTrailing) { CallPicture() }
        .overlay { if pit.calls.isOpen { CallView() } }
        .environment(pit)
        .environment(pit.motion)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .preferredColorScheme(pit.red ? .dark : .light)
        .onChange(of: phase) { _, now in
            if now == .active { pit.refresh(); pit.remind(); pit.calls.listen(); Task { await pit.alerts.look(); await pit.notices.load() } }
            // On the way out too, in case something was just written.
            if now != .inactive { pit.sync.soon(after: 0) }
        }
        .onChange(of: pit.ledger.book) { pit.sync.soon(); pit.remind() }
        .onChange(of: pit.sync.session?.user) { pit.calls.listen(); pit.alerts.account(); Task { await pit.notices.load() } }
        .onChange(of: pit.store.signed) { pit.sync.soon() }
    }
}

/// The four screens, as words at the bottom of the red panel.
struct TabWords: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        // The Floor needs a server, so without one it isn't offered.
        let tabs = Tab.allCases.filter { $0 != .floor || pit.floor.home != nil }
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                let here = pit.tab == tab
                Button { if tab == .floor { pit.floor.path = [] }; pit.show(tab) } label: {
                    Text(tab.rawValue)
                        .font(here ? .pitBold(18) : .custom(PitFont.medium, fixedSize: 18))
                        .fixedSize()
                        .padding(.bottom, 3)
                        .overlay(alignment: .bottom) { if here { Rectangle().frame(height: 3) } }
                        .frame(minWidth: 44, minHeight: 50, alignment: tab == .today ? .leading : tab == tabs.last ? .trailing : .center)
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

/// White page, red panel, four words.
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
                    .foregroundStyle(.white).background(Color.pit)
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(Arrives(part: .page))
                Tray {
                    panel
                    TabWords()
                }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.pit)
        .background { Paper() }
    }
}

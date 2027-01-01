import SwiftUI
import WebRTC

/// The names at the bottom, left to right.
enum Tab: String, CaseIterable { case today = "Today", journal = "Journal", accounts = "Accounts", floor = "Floor", chats = "Chats" }
/// The names under Journal. Each is a page of its own.
enum JournalPart: String, CaseIterable { case trades = "Trades", days = "Days", strategies = "Strategies" }

enum Page: Equatable {
    case tabs, checkIn, plan
    case log(LogView.Kind?)
    case showOnly
    case trade(UUID), moreOfTrade(UUID), details(UUID)
    case close(TradingDay)
    /// The month in numbers, the week's days, and finishing a week.
    case monthInNumbers(TradingDay), thisWeek, week(TradingDay)
    /// One day, and the pages that open from it.
    case day(TradingDay), dayTrades(TradingDay), signed(TradingDay), closed(TradingDay)
    /// Choosing the account of one trade, or of every trade whose account was removed.
    case accountOfTrade(UUID), tradesWithoutAccount
    case account(UUID), addAccount, balance(UUID), rules(UUID)
    case money, entry(Money.Kind)
    case playbook(PlaybookPage)
    case settings, habit, learn, accountAndData, privacyAndHelp, about, sync, pinned, blocked
    case market, newsList
    case websiteTrade(UUID)
    case notices
    /// What may interrupt me, opened from Notices or from Settings.
    case alerts(fromNotices: Bool)
    case boss(PitBoss.Subject), bossSettings
    case whyITrade, badges, communityNeeds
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
    let boss: PitBoss
    let playbook: Playbook
    let floor: Floor
    @ObservationIgnored let motion = Motion()
    /// What Today last said they can still lose, so the next number can count from it.
    @ObservationIgnored var shown: Int?
    var tab = Tab.today { didSet { floor.tabName = tabName } }
    /// What Journal is open at. It stays there while other tabs are looked at.
    var journal = JournalPart.trades { didSet { floor.tabName = tabName } }
    var page = Page.tabs {
        willSet {
            guard newValue != page else { return }
            if newValue == .sync { beforeAccount = page }
            if newValue == .market, page != .newsList { beforeNews = page }
            rememberWay(to: newValue)
            motion.cross()
        }
    }
    /// The account page opens from My account and data and from an empty journal, and goes back to either.
    private(set) var beforeAccount = Page.accountAndData
    /// News and sessions opens from Today, My plan and Settings, and goes back to where it was.
    private(set) var beforeNews = Page.tabs
    /// The list a day was opened from: the month, or the week.
    private(set) var beforeDay = Page.tabs
    /// The list a trade was opened from: a tab's own, or one day's.
    private(set) var beforeTrade = Page.tabs
    /// Learn to journal opens from Settings and from an empty Days.
    private(set) var beforeLearn = Page.settings
    /// Why I trade and Badges open from my page, and from My account and data while nobody is signed in.
    private(set) var beforeProfilePage = Page.tabs
    var day = TradingDay()
    /// Which trades the Journal shows.
    var tradeFilter = TradeFilter()
    /// The earlier week being read, and a day of the earlier month being looked at, both under Days.
    var earlier: TradingDay?
    var earlierMonth: TradingDay?

    init(
        store: Store,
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
    var state: DayState { DayState(checkIn: checkIn, ledger: ledger, day: day) }

    func checkIn(on day: TradingDay) -> CheckIn? { store.signed.last { $0.day == day } }

    /// Whether a day has anything to read back.
    func hasWriting(on day: TradingDay) -> Bool {
        ledger.closing(day) != nil || checkIn(on: day) != nil || !ledger.trades(on: day).isEmpty
    }

    /// The day may have changed while the app was asleep.
    func refresh() {
        let now = TradingDay()
        if now != day { day = now; show(.today) }
        ledger.open(day)
        boss.openIfLocked()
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
    @MainActor var under: String {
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
    @MainActor func name(of page: Page) -> String {
        switch page {
        case .thisWeek: "Week"
        case .dayTrades(let day): ledger.trades(on: day).count.of("trade")
        case .playbook: "Trades and tests"
        default: under
        }
    }

    /// Some pages open from more than one place. Coming back to them from a page of their own changes nothing.
    private func rememberWay(to newPage: Page) {
        switch (newPage, page) {
        case (.day, .tabs), (.day, .thisWeek): beforeDay = page
        case (.trade, .tabs), (.trade, .dayTrades), (.trade, .playbook): beforeTrade = page
        case (.learn, _): beforeLearn = page
        case (.whyITrade, _), (.badges, _): beforeProfilePage = page
        default: break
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
    func show(_ part: JournalPart) { journal = part; show(.journal) }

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

struct RootView: View {
    let pit: Pit
    @Environment(\.scenePhase) private var phase

    /// Signed in, with the app in front.
    private var canHaveNewChats: Bool { phase == .active && pit.floor.home?.isOpen == true }

    /// What someone on the call is showing, a shared screen first.
    private var theirs: RTCVideoTrack? {
        let seen = (pit.calls.sound as? Media)?.pictures ?? []
        return (seen.first(where: \.isScreen) ?? seen.first)?.track
    }

    var body: some View {
        Group {
            switch pit.page {
            case .tabs:
                TabUnderFloorPages {
                    switch pit.tab {
                    case .today: TodayView()
                    case .journal:
                        switch pit.journal {
                        case .trades: TradeListView()
                        case .days: DaysView()
                        case .strategies: StrategiesView()
                        }
                    case .accounts: AccountsView()
                    case .floor: FloorView()
                    case .chats: FloorView(chats: true)
                    }
                }
            case .checkIn: CheckInView(store: pit.store, note: pit.ledger.noteForToday(pit.day)?.note, strategies: pit.playbook.picks(pit.store.signed), leave: pit.leaveCheckIn)
            case .log(let kind): LogView(kind: kind)
            case .showOnly: ShowOnlyView()
            case .trade(let id): TradeView(id: id)
            case .moreOfTrade(let id): TradeExtrasView(id: id)
            case .details(let id): DetailsView(id: id)
            case .plan: PlanView()
            case .close(let day): CloseView(day: day, count: pit.ledger.trades(on: day).count, goal: pit.ledger.noteForToday(day)?.note,
                                                 written: pit.ledger.book.reopened.flatMap { $0.day == day ? $0.note : nil } ?? "")
            case .monthInNumbers(let day): MonthInNumbersView(day: day)
            case .thisWeek: ThisWeekView()
            case .week(let week): WeekView(week: week)
            case .day(let day): DayView(day: day)
            case .dayTrades(let day): DayTradesView(day: day)
            case .signed(let day): DayCheckInView(day: day)
            case .closed(let day): ClosedView(day: day)
            case .accountOfTrade(let id):
                TradeAccountView(
                    trades: pit.ledger.book.trades.filter { $0.id == id },
                    back: "More",
                    way: .moreOfTrade(id)
                )
            case .tradesWithoutAccount:
                TradeAccountView(trades: pit.ledger.book.tradesWithoutTheirAccount, back: "Accounts", way: .tabs)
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
            case .accountAndData: AccountAndDataView()
            case .privacyAndHelp: PrivacyAndHelpView()
            case .about: AboutView()
            case .sync: SyncView()
            case .notices: NoticesView()
            case .alerts(let fromNotices): AlertsView(fromNotices: fromNotices)
            case .market: MarketView()
            case .newsList: NewsListView()
            case .pinned: PinnedView()
            case .blocked: BlockedPage()
            case .websiteTrade(let id): WebsiteTradeView(id: id)
            case .boss(let subject): BossView(subject: subject)
            case .bossSettings: BossSettings()
            case .whyITrade: WhyITradePage()
            case .badges: BadgesPage()
            case .communityNeeds: FloorView(chats: pit.tab == .chats)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { CallStrip() }
        .overlay { MotionLayer(motion: pit.motion).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true) }
        .background { PictureAnchor(window: pit.window, track: theirs, away: phase != .active) }
        .showsCallPicture()
        .overlay { if pit.calls.isOpen { CallView() } }
        .environment(pit)
        .environment(pit.motion)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onChange(of: phase) { _, now in
            if now == .active {
                pit.refresh()
                pit.remind()
                pit.calls.listen()
                Task { await pit.alerts.look(); await pit.notices.load() }
            }
            // On the way out too, in case something was just written.
            if now != .inactive { pit.sync.soon(after: 0) }
        }
        .task(id: canHaveNewChats) {
            if canHaveNewChats { await pit.floor.watchForNewChats() }
        }
        .onChange(of: pit.ledger.book) {
            pit.sync.soon()
            pit.boss.forgetDeletedSubjects()
            pit.remind()
        }
        .onChange(of: pit.sync.session?.user) {
            pit.calls.listen()
            pit.alerts.account()
            Task { await pit.notices.load() }
        }
        .onChange(of: pit.playbook.book) { pit.sync.soon() }
        .onChange(of: pit.store.signed) { pit.sync.soon() }
    }
}

extension Tab {
    var symbol: Symbol {
        switch self {
        case .today: .today
        case .journal: .journal
        case .accounts: .accounts
        case .floor: .floor
        case .chats: .chats
        }
    }
}

/// The tabs at the bottom of the panel, each a symbol over its word. The open one is solid and bold.
struct TabWords: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pit.tabs, id: \.self) { tab in
                Button { pit.show(tab) } label: { label(of: tab) }
                    .buttonStyle(Pressed())
                    .accessibilityAddTraits(pit.tab == tab ? .isSelected : [])
                    .accessibilityIdentifier("tab \(tab.rawValue)")
                    .accessibilityValue(hasNews(tab) ? "New messages" : "")
                    // The words don't grow with the text size, so holding a tab shows it large, as in Apple's own bars.
                    .accessibilityShowsLargeContentViewer {
                        SymbolPicture(symbol: tab.symbol, size: 28, isFilled: pit.tab == tab)
                        Text(tab.rawValue)
                    }
            }
        }
    }

    private func hasNews(_ tab: Tab) -> Bool { tab == .chats && pit.tab != tab && pit.floor.hasNewChats }

    private func label(of tab: Tab) -> some View {
        let isOpen = pit.tab == tab
        return VStack(spacing: 3) {
            // Three people stand wider than the other pictures, so they are drawn smaller to weigh the same.
            SymbolPicture(symbol: tab.symbol, size: tab == .floor ? 16 : 20, isFilled: isOpen)
                .frame(height: 26)
                .overlay(alignment: .topTrailing) {
                    if hasNews(tab) {
                        Color.mark.frame(width: 8, height: 8).offset(x: 6, y: -1).accessibilityHidden(true)
                    }
                }
            Text(tab.rawValue)
                .font(isOpen ? .pitBold(12) : .custom(PitFont.medium, fixedSize: 12))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(isOpen ? Color.panelInk : .soft)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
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
            extra
                .font(.pitLabel(15))
                .foregroundStyle(Color.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // At the largest sizes it would be cut off beside the title, which doesn't grow either.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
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

/// The top of Journal, with the names of its three pages under it. A page can add its own button, such as a filter.
struct JournalTitle<Extra: View>: View {
    var note: String?
    @ViewBuilder var extra: Extra
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(spacing: 0) {
            TabTitle(title: "Journal", note: note) { extra }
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

extension JournalTitle where Extra == EmptyView {
    init(note: String? = nil) {
        self.init(note: note) { EmptyView() }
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
                if pit.ledger.saveFailed || pit.store.saveFailed {
                    Button { pit.saveAgain() } label: {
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

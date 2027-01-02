import SwiftUI
import WebRTC

struct RootView: View {
    let pit: Pit
    @Environment(\.scenePhase) private var phase

    /// Signed in, with the app in front.
    private var canHaveNewChats: Bool { phase == .active && pit.floor.service?.isOpen == true }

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
            case .checkIn:
                CheckInView(
                    store: pit.store,
                    note: pit.ledger.noteForToday(pit.day)?.note,
                    strategies: pit.playbook.picks(pit.store.signed),
                    leave: pit.leaveCheckIn
                )
            case .log(let kind): LogView(kind: kind)
            case .showOnly: ShowOnlyView()
            case .trade(let id): TradeView(id: id)
            case .moreOfTrade(let id): TradeExtrasView(id: id)
            case .details(let id): DetailsView(id: id)
            case .plan: PlanView()
            case .close(let day):
                CloseView(
                    day: day,
                    count: pit.ledger.trades(on: day).count,
                    goal: pit.ledger.noteForToday(day)?.note,
                    written: pit.ledger.book.reopened.flatMap { $0.day == day ? $0.note : nil } ?? ""
                )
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
                Task {
                    await pit.alerts.look()
                    await pit.notices.load()
                }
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

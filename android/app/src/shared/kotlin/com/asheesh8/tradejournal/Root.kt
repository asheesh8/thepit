package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.accounts.AccountView
import com.asheesh8.tradejournal.accounts.AccountsView
import com.asheesh8.tradejournal.accounts.AddAccountView
import com.asheesh8.tradejournal.accounts.BalanceView
import com.asheesh8.tradejournal.accounts.EntryView
import com.asheesh8.tradejournal.accounts.LimitMovesView
import com.asheesh8.tradejournal.accounts.MoneyView
import com.asheesh8.tradejournal.accounts.RulesView
import com.asheesh8.tradejournal.badges.BadgesView
import com.asheesh8.tradejournal.calls.UnderCalls
import com.asheesh8.tradejournal.calls.isInStrip
import com.asheesh8.tradejournal.checkin.CheckInView
import com.asheesh8.tradejournal.communityneeds.CommunityNeedsView
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.floor.BlockedPage
import com.asheesh8.tradejournal.floor.FloorView
import com.asheesh8.tradejournal.floor.LocalBase
import com.asheesh8.tradejournal.floor.MeView
import com.asheesh8.tradejournal.floor.Over
import com.asheesh8.tradejournal.floor.PersonStrategiesView
import com.asheesh8.tradejournal.floor.Trouble
import com.asheesh8.tradejournal.floor.tryQuietly
import com.asheesh8.tradejournal.log.AccountOfTradeView
import com.asheesh8.tradejournal.log.LogView
import com.asheesh8.tradejournal.log.ShowOnlyView
import com.asheesh8.tradejournal.log.TradeDetailsView
import com.asheesh8.tradejournal.log.TradePricesView
import com.asheesh8.tradejournal.log.TradeView
import com.asheesh8.tradejournal.log.TradesWithoutAccountView
import com.asheesh8.tradejournal.market.NewsDatesView
import com.asheesh8.tradejournal.market.NewsView
import com.asheesh8.tradejournal.navigation.LargeTab
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.notices.InterruptionsView
import com.asheesh8.tradejournal.notices.NoticesView
import com.asheesh8.tradejournal.pitboss.BossDetailView
import com.asheesh8.tradejournal.pitboss.BossSettingsView
import com.asheesh8.tradejournal.pitboss.BossView
import com.asheesh8.tradejournal.playbook.AddLineView
import com.asheesh8.tradejournal.playbook.EditStrategyView
import com.asheesh8.tradejournal.playbook.LinkTradeView
import com.asheesh8.tradejournal.playbook.OneTestView
import com.asheesh8.tradejournal.playbook.ReportStrategyView
import com.asheesh8.tradejournal.playbook.RestOfStrategyView
import com.asheesh8.tradejournal.playbook.SharedStrategiesView
import com.asheesh8.tradejournal.playbook.SharedStrategyView
import com.asheesh8.tradejournal.playbook.StrategyPictureView
import com.asheesh8.tradejournal.playbook.StrategyRecordView
import com.asheesh8.tradejournal.playbook.StrategyView
import com.asheesh8.tradejournal.playbook.TaughtView
import com.asheesh8.tradejournal.playbook.TestingView
import com.asheesh8.tradejournal.playbook.WriteStrategyView
import com.asheesh8.tradejournal.playbook.WriteUpTestsView
import com.asheesh8.tradejournal.profile.WhyITradeView
import com.asheesh8.tradejournal.review.CloseView
import com.asheesh8.tradejournal.review.DayCloseView
import com.asheesh8.tradejournal.review.DayTradesView
import com.asheesh8.tradejournal.review.DayView
import com.asheesh8.tradejournal.review.JournalView
import com.asheesh8.tradejournal.review.MonthNumbersView
import com.asheesh8.tradejournal.review.TheWeekView
import com.asheesh8.tradejournal.review.WeekView
import com.asheesh8.tradejournal.review.WhatTheySayView
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.settings.AboutView
import com.asheesh8.tradejournal.settings.AccountAndDataView
import com.asheesh8.tradejournal.settings.HabitView
import com.asheesh8.tradejournal.settings.LearnView
import com.asheesh8.tradejournal.settings.PrivacyAndHelpView
import com.asheesh8.tradejournal.settings.SettingsView
import com.asheesh8.tradejournal.shared.LocalInk
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalMargin
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Look
import com.asheesh8.tradejournal.shared.Platform
import com.asheesh8.tradejournal.shared.pause
import com.asheesh8.tradejournal.sync.PinnedView
import com.asheesh8.tradejournal.sync.SyncView
import com.asheesh8.tradejournal.sync.WebsiteTradeView
import com.asheesh8.tradejournal.today.FeelingsView
import com.asheesh8.tradejournal.today.SignedView
import com.asheesh8.tradejournal.today.TodayView
import kotlin.math.floor

@Composable
fun Root(pit: Pit, platform: Platform) {
    val density = LocalDensity.current
    val look = if (platform.night()) Look.night else Look.day
    CompositionLocalProvider(
        LocalPit provides pit,
        LocalPlatform provides platform,
        LocalLook provides look,
        LocalSurface provides look.onPaper,
        LocalInk provides look.ink,
        // Text grows with the phone's setting up to twice its size. Past that there is no room left for the answers.
        // The check-in fills its pages with large words already, so it stops a little sooner.
        LocalDensity provides
            Density(density.density, minOf(density.fontScale, if (pit.page == Page.CheckingIn) 1.6f else 2f)),
    ) {
        // The strip of a call lies behind the clock, in the opposite color.
        val top = if (pit.calls?.isInStrip == true) look.on else look.paper
        platform.Bars(top.luminance() < 0.5f, look.panel.luminance() < 0.5f)
        BoxWithConstraints(Modifier.fillMaxSize().background(look.paper)) {
            // On tablets and unfolded phones the words keep a phone's line length, in the middle of a full page of
            // color.
            val column = minOf(maxWidth, 480.dp)
            CompositionLocalProvider(
                LocalScale provides ((maxHeight - 60.dp) / 780.dp).coerceIn(0.7f, 1f),
                LocalWidth provides column - 48.dp,
                LocalMargin provides 24.dp + (maxWidth - column) / 2,
            ) {
                UnderCalls { Here(pit) }
                pit.heldTab?.let { LargeTab(it, Modifier.align(Alignment.Center)) }
            }
        }
    }
}

/** The open page, and what the app does by itself while it is open. */
@Composable
private fun Here(pit: Pit) {
    KeepUp(pit)
    val page = pit.page
    if (page == Page.Tabs)
        LocalPlatform.current.Back(pit.tab != Tab.Today) {
            if (pit.earlier != null) pit.earlier = null else pit.show(Tab.Today)
        }
    OpenPage(pit, page)
}

@Composable
private fun KeepUp(pit: Pit) {
    // For my photo at the top of each tab. It says nothing when it doesn't come.
    LaunchedEffect(pit) { if (pit.floor.service?.isOpen == true && pit.floor.me == null) pit.floor.enter() }
    val me = pit.floor.me?.id
    LaunchedEffect(pit, me, pit.visits) {
        if (me == null) return@LaunchedEffect
        tryQuietly { pit.floor.notices.load(me) }
        tryQuietly { pit.shareInterruptions() }
    }
    LaunchedEffect(pit, pit.sync.isOn, pit.visits) { pit.openReach() }
    // Only while the app is open, and not on the Chats tab, which looks more often itself.
    val isSignedIn = pit.floor.me != null
    LaunchedEffect(pit, isSignedIn, pit.tab == Tab.Chats) {
        while (isSignedIn && pit.tab != Tab.Chats) {
            pit.floor.checkForMessages()
            pause(seconds = 60)
        }
    }
    LaunchedEffect(pit, me, pit.sync.isOn, pit.visits) { pit.calls?.listen() }
}

@Composable
private fun OpenTab(tab: Tab) =
    when (tab) {
        Tab.Today -> TodayView()
        Tab.Journal -> JournalView()
        Tab.Accounts -> AccountsView()
        // Both are the same page with another list at the bottom, so what is open on one is never lost to the other.
        Tab.Floor -> FloorView(chats = false)
        Tab.Chats -> FloorView(chats = true)
    }

/** Every page the app has, and what shows it. */
@Composable
private fun OpenPage(pit: Pit, page: Page) {
    when (page) {
        Page.Tabs -> OpenTab(pit.tab)
        Page.CheckingIn -> key(pit.day) { CheckInView(pit.ledger.noteForToday(pit.day)?.second) }
        is Page.Logging -> LogView(page.kind)
        is Page.OneTrade -> key(page) { TradeView(page.id) }
        is Page.Close -> CloseView(page.day)
        is Page.Week -> WeekView(page.week)
        is Page.Day -> DayView(page.day)
        is Page.OneAccount -> AccountView(page.id)
        Page.AddAccount -> AddAccountView()
        is Page.Balance -> BalanceView(page.id)
        is Page.Rules -> RulesView(page.id)
        is Page.Entry -> EntryView(page.kind)
        is Page.Signed -> SignedView(page.day)
        is Page.Feelings -> FeelingsView(page.day)
        is Page.DayTrades -> DayTradesView(page.day)
        is Page.DayClose -> DayCloseView(page.day)
        is Page.MonthNumbers -> MonthNumbersView(page.day)
        Page.ShowOnly -> ShowOnlyView()
        is Page.TradeDetails -> key(page) { TradeDetailsView(page.id) }
        is Page.TradePrices -> TradePricesView(page.id)
        is Page.AccountOfTrade -> AccountOfTradeView(page.id)
        Page.TradesWithoutAccount -> TradesWithoutAccountView()
        is Page.LinkTrade -> LinkTradeView(page.id)
        Page.WriteStrategy -> WriteStrategyView()
        is Page.OneStrategy -> key(page) { StrategyView(page.id) }
        is Page.RestOfStrategy -> RestOfStrategyView(page.id)
        is Page.RenameStrategy -> EditStrategyView(page.id, line = null)
        is Page.EditLine -> key(page) { EditStrategyView(page.id, page.line) }
        is Page.AddLine -> AddLineView(page.id)
        is Page.StrategyPicture -> StrategyPictureView(page.id)
        is Page.StrategyRecord -> key(page) { StrategyRecordView(page.id) }
        is Page.Testing -> TestingView(page.id)
        is Page.OneTest -> key(page) { OneTestView(page.id) }
        is Page.WriteUpTests -> WriteUpTestsView(page.id)
        is Page.Taught -> TaughtView(page.id)
        Page.SharedStrategies -> SharedStrategiesView()
        is Page.PersonStrategies -> PersonStrategiesView(page.id, page.name)
        is Page.SharedStrategy -> SharedStrategyView(page.id)
        is Page.ReportStrategy -> ReportStrategyView(page)
        is Page.Boss -> key(page) { BossView(page.subject) }
        is Page.BossDetail -> BossDetailView(page)
        Page.BossSettings -> BossSettingsView()
        is Page.LimitMoves -> LimitMovesView(page.id)
        Page.FeesAndPayouts -> MoneyView()
        Page.News -> NewsView()
        Page.NewsDates -> NewsDatesView()
        // Pages from the Floor can open over this one: changing it, and seeing it as others do.
        Page.Me -> UnderFloorPages("My page") { MeView() }
        Page.BlockedPeople -> UnderFloorPages("People I blocked") { BlockedPage() }
        Page.CommunityNeeds -> CompositionLocalProvider(LocalBase provides "Community Needs") { CommunityNeedsView() }
        Page.WhyITrade -> WhyITradeView()
        Page.Badges -> BadgesView()
        Page.AccountAndData -> AccountAndDataView()
        Page.PrivacyAndHelp -> PrivacyAndHelpView()
        Page.Settings -> SettingsView()
        Page.Notices -> NoticesView()
        Page.Interruptions -> InterruptionsView()
        is Page.TheWeek -> key(page) { TheWeekView(page.week) }
        Page.WhatTheySay -> WhatTheySayView()
        Page.HabitChoice -> HabitView()
        Page.Learn -> LearnView()
        Page.About -> AboutView()
        Page.ThePitAccount -> SyncView()
        Page.Pinned -> PinnedView()
        is Page.WebsiteTrade -> WebsiteTradeView(page.id)
    }
}

/** A page of the journal that pages from the Floor can open over. */
@Composable
private fun UnderFloorPages(name: String, page: @Composable () -> Unit) =
    CompositionLocalProvider(LocalBase provides name) {
        Box(Modifier.fillMaxSize()) {
            Over(page)
            Trouble()
        }
    }

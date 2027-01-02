package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.rules.json
import kotlin.math.floor
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.serializer

/** Half-finished answers, kept if Android closes the app in the background. */
@Composable
fun <T> rememberDraft(serializer: KSerializer<T>, vararg keys: Any?, first: () -> T): MutableState<T> =
    rememberSaveable(
        inputs = keys,
        saver =
            Saver(
                { json.encodeToString(serializer, it.value) },
                { saved ->
                    mutableStateOf(
                        try {
                            json.decodeFromString(serializer, saved)
                        } catch (_: IllegalArgumentException) {
                            first()
                        }
                    )
                },
            ),
    ) {
        mutableStateOf(first())
    }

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

@Composable
private fun Here(pit: Pit) {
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
    val page = pit.page
    if (page == Page.Tabs)
        LocalPlatform.current.Back(pit.tab != Tab.Today) {
            if (pit.earlier != null) pit.earlier = null else pit.show(Tab.Today)
        }
    when (page) {
        Page.Tabs ->
            when (pit.tab) {
                Tab.Today -> TodayView()
                Tab.Journal -> JournalView()
                Tab.Accounts -> AccountsView()
                // Both are the same page with another list at the bottom, so what is open on one is never lost to the
                // other.
                Tab.Floor -> FloorView(chats = false)
                Tab.Chats -> FloorView(chats = true)
            }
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

package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.json
import kotlin.math.floor
import kotlin.math.max
import kotlinx.coroutines.delay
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

/** Leaves room for the clock and battery. */
@Composable fun Modifier.belowClock() = windowInsetsPadding(WindowInsets.statusBars)

/** The gesture bar, or the keyboard while it is open. */
@Composable
fun bottomSpace(): Dp = WindowInsets.navigationBars.union(WindowInsets.ime).asPaddingValues().calculateBottomPadding()

/** A row that puts its parts at both ends. */
@Composable
fun Ends(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) =
    Row(modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically, content)

/** Plain buttons side by side. Each gets its share of the line, and no more. */
@Composable
fun Choices(vararg buttons: Pair<String, () -> Unit>) =
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
        buttons.forEachIndexed { i, (label, action) ->
            Plain(
                label,
                Modifier.weight(label.length + 2f),
                align =
                    if (i == 0) Alignment.CenterStart
                    else if (i == buttons.lastIndex) Alignment.CenterEnd else Alignment.Center,
                onClick = action,
            )
        }
    }

/** The tabs, at the bottom of the panel: a symbol with its word under it. The open one is filled. */
@Composable
fun TabBar() {
    val pit = LocalPit.current
    val floor = pit.floor
    // Two of them need a server, so without one they aren't offered.
    val tabs = Tab.entries.filter { !it.shared || floor.service != null }
    Row(Modifier.fillMaxWidth()) {
        for (tab in tabs) {
            val isOpen = pit.tab == tab
            val hasNews = tab == Tab.Chats && !isOpen && floor.waiting
            TabButton(tab, isOpen, hasNews, Modifier.weight(1f)) { pit.show(tab) }
        }
    }
}

@Composable
private fun TabButton(tab: Tab, isOpen: Boolean, hasNews: Boolean, modifier: Modifier, open: () -> Unit) {
    val look = LocalLook.current
    // Five words have to fit beside each other, so large text makes them only a little larger.
    val letters = if (stacked) 14.dp else 12.dp
    val says = if (hasNews) "${tab.title}, something new" else tab.title
    val touch = remember { MutableInteractionSource() }
    ShowLargeWhileHeld(tab, touch)
    Tap(open, modifier, says, "tab ${tab.title}", chosen = isOpen, align = Alignment.Center, touch = touch) {
        Ink(if (isOpen) look.panelInk else look.soft) {
            Column(Modifier.padding(vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.newsMark(hasNews, look.panelMark)) { Picture(tab.symbol, 26.dp, isFilled = isOpen) }
                OneLine(tab.title, letters.fixed, weight = if (isOpen) Bold else Medium, tracking = 0f)
            }
        }
    }
}

/** The words under the symbols are small and hardly grow, so a finger that stays on a tab shows it large. */
@Composable
private fun ShowLargeWhileHeld(tab: Tab, touch: InteractionSource) {
    val pit = LocalPit.current
    val isPressed by touch.collectIsPressedAsState()
    LaunchedEffect(isPressed) {
        if (isPressed) {
            delay(LONG_PRESS_MILLIS)
            pit.heldTab = tab
        } else if (pit.heldTab == tab) pit.heldTab = null
    }
    // A page can close under the finger, and then nothing says that it was lifted.
    DisposableEffect(tab) { onDispose { if (pit.heldTab == tab) pit.heldTab = null } }
}

private const val LONG_PRESS_MILLIS = 500L

/** Letting go opens the tab, and sliding off it first does not. */
@Composable
private fun LargeTab(tab: Tab, modifier: Modifier) {
    val look = LocalLook.current
    Ink(look.buttonInk) {
        Column(
            modifier.background(look.button).padding(horizontal = 36.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Picture(tab.symbol, 84.dp, isFilled = true)
            Gap(8)
            OneLine(tab.title, 44.dp.fixed, tracking = 0f)
        }
    }
}

/** The page, the panel, the tabs. */
@Composable
fun Screen(
    top: @Composable () -> Unit,
    panel: @Composable ColumnScope.() -> Unit = {},
    /** How far the panel's first line is from its edge. */
    above: Dp = 14.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val pit = LocalPit.current
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        top()
        if (pit.ledger.saveFailed || pit.store.saveFailed || pit.playbook.saveFailed)
            On(LocalLook.current.onPanel) {
                Tap(
                    {
                        pit.ledger.save()
                        pit.store.save()
                        pit.playbook.save()
                    },
                    Modifier.fillMaxWidth()
                        .background(LocalSurface.current.back)
                        .marked(true)
                        .page()
                        .padding(vertical = 12.dp),
                ) {
                    Label(
                        "This phone is full or locked, so the last thing you wrote isn’t saved. Tap to try again.",
                        16,
                    )
                }
            }
        Box(Modifier.fillMaxWidth().weight(1f), content = content)
        Hair()
        Tray(top = above) {
            panel()
            TabBar()
        }
    }
}

/** Words that scroll when they don't fit. */
@Composable
fun Scrolling(gap: Int = 20, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).page(20.dp).padding(bottom = 24.dp),
        Arrangement.spacedBy(gap.dp),
        content = content,
    )

/** A large tappable line on the panel. */
@Composable
fun Shout(label: String, size: Int = 56, onClick: () -> Unit) =
    Answer(label, size, (size * 1.4f).toInt(), onClick = onClick)

/**
 * With a keyboard, the largest text and a small phone there can be no room left for a line. Half of one is worse than
 * none.
 */
private fun Modifier.wholeOrNothing() = layout { measurable, constraints ->
    val words = measurable.measure(constraints)
    layout(words.width, words.height) { if (words.height >= 56.dp.roundToPx()) words.place(0, 0) }
}

/** A question: the sentence so far on the page, the answers on the panel. */
@Composable
fun Asking(
    left: String,
    phrases: List<Phrase>,
    largest: Int,
    cancel: () -> Unit,
    back: (() -> Unit)? = null,
    /** Which question this is, and of how many. */
    at: Pair<Int, Int>? = null,
    answers: @Composable () -> Unit,
) {
    LocalPlatform.current.Back(true, back ?: cancel)
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper).belowClock()) {
        TopBar(if (back != null) "Back" else left, back) { Small("Cancel", onClick = cancel) }
        if (at != null) Ticks(at.first, at.second)
        SentenceView(
            phrases,
            largest.toFloat(),
            Modifier.weight(1f).wholeOrNothing().fillMaxWidth().page(20.dp).padding(bottom = 14.dp),
            scrolls = true,
        )
        answers()
    }
}

/** A list of answers that scrolls inside the panel when there are many. */
@Composable
fun Many(most: Int, content: @Composable ColumnScope.() -> Unit) =
    Column(
        Modifier.heightIn(max = (most * LocalScale.current).dp).verticalScroll(rememberScrollState()),
        content = content,
    )

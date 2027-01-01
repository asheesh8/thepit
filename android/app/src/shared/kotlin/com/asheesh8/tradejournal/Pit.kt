package com.asheesh8.tradejournal

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.Server
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.Store
import com.asheesh8.tradejournal.rules.Sync
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.session
import kotlin.math.floor
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** The tabs, in order. This is the only list of them. */
enum class Tab(val title: String, val symbol: Symbol, /** Needs ThePit's server. */ val shared: Boolean = false) {
    today("Today", Symbol.Home),
    journal("Journal", Symbol.Book),
    accounts("Accounts", Symbol.Wallet),
    floor("Floor", Symbol.People, shared = true),
    chats("Chats", Symbol.Chats, shared = true),
}

enum class Kind(val label: String) { lost("lost money"), made("made money"), even("broke even") }

/** What the list of trades is narrowed to. Null is everything. */
@Serializable
data class Sift(val plan: Boolean? = null, val session: Session? = null, val account: String? = null) {
    val isOn get() = this != Sift()
    fun takes(trade: Trade) = (plan == null || trade.inPlan == plan) && (session == null || trade.session == session) && (account == null || trade.account == account)
}

@Serializable
sealed interface Page {
    @Serializable data object Tabs : Page
    @Serializable data object CheckingIn : Page
    @Serializable data class Logging(val kind: Kind?) : Page
    @Serializable data class OneTrade(val id: String) : Page
    @Serializable data class Close(val day: TradingDay) : Page
    @Serializable data class Week(val week: TradingDay) : Page
    @Serializable data class Day(val day: TradingDay) : Page
    @Serializable data class OneAccount(val id: String) : Page
    @Serializable data object AddAccount : Page
    @Serializable data class Balance(val id: String) : Page
    @Serializable data class Rules(val id: String) : Page
    @Serializable data class Entry(val kind: MoneyKind) : Page
    /** The check-in signed for a day. */
    @Serializable data class Signed(val day: TradingDay) : Page
    /** How they slept and felt that morning. */
    @Serializable data class Feelings(val day: TradingDay) : Page
    @Serializable data class DayTrades(val day: TradingDay) : Page
    /** What was written at a day's close. */
    @Serializable data class DayClose(val day: TradingDay) : Page
    /** A month added up. Any day of it will do. */
    @Serializable data class MonthNumbers(val day: TradingDay) : Page
    /** Choosing which trades Journal shows. */
    @Serializable data object ShowOnly : Page
    @Serializable data class TradeDetails(val id: String) : Page
    @Serializable data class LimitMoves(val id: String) : Page
    @Serializable data object FeesAndPayouts : Page
    @Serializable data object News : Page
    @Serializable data object NewsDates : Page
    @Serializable data object Me : Page
    @Serializable data object Settings : Page
    /** One week in limits kept. The latest one when it isn't said. */
    @Serializable data class TheWeek(val week: TradingDay? = null) : Page
    @Serializable data object WhatTheySay : Page
    @Serializable data object HabitChoice : Page
    @Serializable data object Learn : Page
    @Serializable data object About : Page
    @Serializable data object ThePitAccount : Page
    @Serializable data object Pinned : Page
    @Serializable data class WebsiteTrade(val id: String) : Page
}

val LocalPit = staticCompositionLocalOf<Pit> { error("No pit") }

/** ThePit's server. Signing in appears once both are filled in, and nothing can be sent before that. */
object Home {
    private val address: String? = null
    /** The publishable key, which the website already shows to everyone. Never the secret one. */
    private const val KEY = ""
    val server: Server? get() = address?.let { Server(it, KEY) }
}

/** Where the trader is, and what the app knows. One per app. */
class Pit(private val kept: Store, private val books: Ledger, private val account: Sync, val floor: Floor, private val scope: CoroutineScope) {
    /** Goes up with every change to what is kept, so the screens draw again. */
    private var changes by mutableStateOf(0)
    val store: Store get() { changes; return kept }
    val ledger: Ledger get() { changes; return books }
    val sync: Sync get() { changes; return account }
    /** For what takes a moment. It finishes even if the trader leaves the page. */
    fun work(job: suspend () -> Unit) { scope.launch { job() } }

    var tab by mutableStateOf(Tab.today)
    /** Which part of Journal is open: trades or days. */
    var days by mutableStateOf(false)
    private var now by mutableStateOf<Page>(Page.Tabs)
    /** The tab under a finger that has stayed on it, which is then shown large. */
    var heldTab by mutableStateOf<Tab?>(null)
    /** The pages under this one, oldest first. Back goes to the last of them. */
    private var under by mutableStateOf(emptyList<Page>())
    var page: Page
        get() = now
        set(value) { now = value; if (value == Page.Tabs) under = emptyList() }
    /** Opens a page to read, on top of this one. */
    fun open(page: Page) { under = under + now; now = page }
    fun back() { now = under.lastOrNull() ?: Page.Tabs; under = under.dropLast(1) }
    /** What the page behind this one is called. */
    val behind: String get() = when (val page = under.lastOrNull() ?: Page.Tabs) {
        is Page.Day -> page.day.name
        is Page.DayTrades -> "${ledger.trades(page.day).size.of("trade")}"
        is Page.Signed -> "My plan"
        is Page.MonthNumbers -> "Numbers"
        is Page.LimitMoves -> "Its limit"
        Page.News -> "News"
        Page.FeesAndPayouts -> "Fees"
        is Page.OneTrade -> "Trade"
        is Page.OneAccount -> ledger.account(page.id)?.name ?: "Account"
        is Page.TheWeek -> "The week"
        Page.Me -> "My page"
        Page.Settings -> "Settings"
        else -> tab.title
    }
    /** Which trades Journal shows. */
    var sift by mutableStateOf(Sift())
    var day by mutableStateOf(TradingDay.at())
        private set
    /** A day of the earlier month being read in Journal. */
    var earlier by mutableStateOf<TradingDay?>(null)

    init {
        var signed = kept.signed
        var book = books.book
        kept.changed = { changes++; if (signed !== kept.signed) { signed = kept.signed; account.soon() } }
        books.changed = { changes++; if (book !== books.book) { book = books.book; account.soon() } }
        account.changed = { changes++ }
        refresh()
        if (state.page is DayState.Page.NotCheckedIn) openCheckIn()
    }

    val checkIn: CheckIn get() = store.today(day)
    val state: DayState get() = DayState.of(checkIn, ledger, day)

    fun checkIn(on: TradingDay): CheckIn? = store.signed.lastOrNull { it.day == on }

    /** The day may have changed while the app was asleep. */
    fun refresh() {
        val now = TradingDay.at()
        if (now != day) { day = now; show(Tab.today) }
        ledger.open(day)
    }

    fun openCheckIn() {
        store.replace(ledger.rooms(day, checkIn.account?.name ?: store.previousPlan(day)?.account?.name))
        page = Page.CheckingIn
    }

    fun leaveCheckIn() {
        checkIn.account?.let { ledger.take(it) }
        show(Tab.today)
    }

    fun show(tab: Tab) { this.tab = tab; page = Page.Tabs; earlier = null; floor.path.clear() }

    /** They chose to stop for the day. */
    fun stop() = ledger.stop(day)
    /** The walk is over, or the size is down. */
    fun carryOn() = ledger.change { it.copy(hold = null) }

    /** A day that was traded or checked in and never closed: today, or the trading day before. */
    val unclosed: TradingDay?
        get() = listOf(day.previous, day).lastOrNull { ledger.closing(it) == null && (checkIn(it) != null || ledger.trades(it).isNotEmpty()) }

    fun erase() { ledger.erase(); store.erase(); floor.erase(); show(Tab.today) }

    // Android may close an app in the background. This brings the trader back to the page they were on.

    @Serializable private data class Place(val tab: Tab, val page: Page, val day: TradingDay, val earlier: TradingDay?, val days: Boolean = false, val under: List<Page> = emptyList(), val sift: Sift = Sift())
    val place: String get() = json.encodeToString(Place.serializer(), Place(tab, page, day, earlier, days, under, sift))
    fun restore(place: String) {
        val was = try { json.decodeFromString(Place.serializer(), place) } catch (_: IllegalArgumentException) { return }
        if (was.day == day) { tab = was.tab; page = was.page; earlier = was.earlier; days = was.days; under = was.under; sift = was.sift }
    }

}

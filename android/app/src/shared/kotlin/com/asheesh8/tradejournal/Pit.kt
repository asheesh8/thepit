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
import com.asheesh8.tradejournal.rules.Store
import com.asheesh8.tradejournal.rules.Sync
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

enum class Tab(val title: String) { today("Today"), log("Log"), accounts("Accounts"), review("Review") }

enum class Kind(val label: String) { lost("lost money"), made("made money"), even("broke even") }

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
    @Serializable data object MoneyList : Page
    @Serializable data class Entry(val kind: MoneyKind) : Page
    @Serializable data object Settings : Page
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
class Pit(private val kept: Store, private val books: Ledger, private val account: Sync, private val scope: CoroutineScope) {
    /** Goes up with every change to what is kept, so the screens draw again. */
    private var changes by mutableStateOf(0)
    val store: Store get() { changes; return kept }
    val ledger: Ledger get() { changes; return books }
    val sync: Sync get() { changes; return account }
    /** For what takes a moment. It finishes even if the trader leaves the page. */
    fun work(job: suspend () -> Unit) { scope.launch { job() } }

    var tab by mutableStateOf(Tab.today)
    var page by mutableStateOf<Page>(Page.Tabs)
    var day by mutableStateOf(TradingDay.at())
        private set
    /** The earlier week being read in Review. */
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

    fun show(tab: Tab) { this.tab = tab; page = Page.Tabs; earlier = null }

    /** They chose to stop for the day. */
    fun stop() = ledger.stop(day)
    /** The walk is over, or the size is down. */
    fun carryOn() = ledger.change { it.copy(hold = null) }

    /** A day that was traded or checked in and never closed: today, or the trading day before. */
    val unclosed: TradingDay?
        get() = listOf(day.previous, day).lastOrNull { ledger.closing(it) == null && (checkIn(it) != null || ledger.trades(it).isNotEmpty()) }

    /** What the whole page is, also behind the clock and battery. */
    val behind: Surface
        get() {
            if (page == Page.CheckingIn) return if (checkIn.signedAt != null) Look.onMark else Look.onPaper
            if (page != Page.Tabs || tab != Tab.today) return Look.onPaper
            return when (val at = state.page) {
                is DayState.Page.Holding -> Look.onMark
                is DayState.Page.Stopped -> if (at.why.isLimit) Look.onMark else Look.onPaper
                else -> Look.onPaper
            }
        }

    fun erase() { ledger.erase(); store.erase(); show(Tab.today) }

    // Android may close an app in the background. This brings the trader back to the page they were on.

    @Serializable private data class Place(val tab: Tab, val page: Page, val day: TradingDay, val earlier: TradingDay?)
    val place: String get() = json.encodeToString(Place.serializer(), Place(tab, page, day, earlier))
    fun restore(place: String) {
        val was = try { json.decodeFromString(Place.serializer(), place) } catch (_: IllegalArgumentException) { return }
        if (was.day == day) { tab = was.tab; page = was.page; earlier = was.earlier }
    }

}

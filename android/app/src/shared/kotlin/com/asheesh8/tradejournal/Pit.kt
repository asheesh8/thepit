package com.asheesh8.tradejournal

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.asheesh8.tradejournal.rules.BossSubject
import com.asheesh8.tradejournal.rules.Calls
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.InterruptionChoices
import com.asheesh8.tradejournal.rules.Interruptions
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.PhoneReach
import com.asheesh8.tradejournal.rules.PitBoss
import com.asheesh8.tradejournal.rules.Playbook
import com.asheesh8.tradejournal.rules.PlaybookSync
import com.asheesh8.tradejournal.rules.Server
import com.asheesh8.tradejournal.rules.Session
import com.asheesh8.tradejournal.rules.Store
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.Sync
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.findReminderTimes
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.session
import com.asheesh8.tradejournal.rules.times
import java.time.Instant
import kotlin.math.floor
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** The tabs, in order. This is the only list of them. */
enum class Tab(
    val title: String,
    val symbol: Symbol,
    /** Needs ThePit's server. */
    val shared: Boolean = false,
) {
    today("Today", Symbol.Home),
    journal("Journal", Symbol.Book),
    accounts("Accounts", Symbol.Wallet),
    floor("Floor", Symbol.People, shared = true),
    chats("Chats", Symbol.Chats, shared = true),
}

/** The parts of Journal, in order. */
enum class JournalPart(val title: String) {
    Trades("Trades"),
    Days("Days"),
    Strategies("Strategies"),
}

enum class Kind(val label: String) {
    lost("lost money"),
    made("made money"),
    even("broke even"),
}

/** What the list of trades is narrowed to. Null is everything. */
@Serializable
data class Sift(val plan: Boolean? = null, val session: Session? = null, val account: String? = null) {
    val isOn
        get() = this != Sift()

    fun takes(trade: Trade) =
        (plan == null || trade.inPlan == plan) &&
            (session == null || trade.session == session) &&
            (account == null || trade.account == account)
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

    /** Prices and risk, added to a trade afterwards. */
    @Serializable data class TradePrices(val id: String) : Page

    /** Choosing the account of one trade. */
    @Serializable data class AccountOfTrade(val id: String) : Page

    /** Choosing an account for every trade whose own was removed. */
    @Serializable data object TradesWithoutAccount : Page

    /** Which strategy a trade was of. */
    @Serializable data class LinkTrade(val id: String) : Page

    @Serializable data object WriteStrategy : Page

    @Serializable data class OneStrategy(val id: String) : Page

    /** The lines that aren't needed in the moment. */
    @Serializable data class RestOfStrategy(val id: String) : Page

    @Serializable data class RenameStrategy(val id: String) : Page

    @Serializable data class EditLine(val id: String, val line: StrategyLine) : Page

    /** Choosing which line to add. */
    @Serializable data class AddLine(val id: String) : Page

    @Serializable data class StrategyPicture(val id: String) : Page

    /** A strategy's trades and tests. */
    @Serializable data class StrategyRecord(val id: String) : Page

    @Serializable data class Testing(val id: String) : Page

    @Serializable data class OneTest(val id: String) : Page

    @Serializable data class WriteUpTests(val id: String) : Page

    /** What a strategy's tests taught. */
    @Serializable data class Taught(val id: String) : Page

    @Serializable data object SharedStrategies : Page

    /** What one person on the Floor shares. */
    @Serializable data class PersonStrategies(val id: String, val name: String) : Page

    @Serializable data class SharedStrategy(val id: String) : Page

    @Serializable data class ReportStrategy(val id: String, val by: String, val name: String) : Page

    /** Asking Pit Boss about a trade or a day, and what it said. */
    @Serializable data class Boss(val subject: BossSubject) : Page

    /** One reason in an answer, or the words it was about. */
    @Serializable data class BossDetail(val subject: BossSubject, val label: String) : Page

    @Serializable data object BossSettings : Page

    @Serializable data class LimitMoves(val id: String) : Page

    @Serializable data object FeesAndPayouts : Page

    @Serializable data object News : Page

    @Serializable data object NewsDates : Page

    @Serializable data object Me : Page

    @Serializable data object Settings : Page

    /** What others did that is about me. */
    @Serializable data object Notices : Page

    /** What may interrupt me. */
    @Serializable data object Interruptions : Page

    /** One week in limits kept. The latest one when it isn't said. */
    @Serializable data class TheWeek(val week: TradingDay? = null) : Page

    @Serializable data object WhatTheySay : Page

    @Serializable data object HabitChoice : Page

    @Serializable data object Learn : Page

    @Serializable data object About : Page

    /** What is kept about the trader: their ThePit account, and what is on this phone. */
    @Serializable data object AccountAndData : Page

    @Serializable data object PrivacyAndHelp : Page

    @Serializable data object BlockedPeople : Page

    @Serializable data object CommunityNeeds : Page

    /** Why this trader trades, in their own words. */
    @Serializable data object WhyITrade : Page

    @Serializable data object Badges : Page

    @Serializable data object ThePitAccount : Page

    @Serializable data object Pinned : Page

    @Serializable data class WebsiteTrade(val id: String) : Page
}

/** Sets the phone to remind the trader to close the day at these times, in place of the ones it had. */
fun interface Reminders {
    fun plan(times: List<Instant>)
}

val LocalPit = staticCompositionLocalOf<Pit> { error("No pit") }

/** ThePit's server. Signing in appears once both are filled in, and nothing can be sent before that. */
object Home {
    private val address: String? = null
    /** The publishable key, which the website already shows to everyone. Never the secret one. */
    private const val KEY = ""
    val server: Server?
        get() = address?.let { Server(it, KEY) }

    /** Null until there is one, and then no message reaches a closed phone. */
    val google: GoogleProject? = null
}

/** Google's names for this app, from its Firebase page. Every app carries its own openly, so none is a secret. */
class GoogleProject(val id: String, val appId: String, val apiKey: String, val senderId: String)

/** Where the trader is, and what the app knows. One per app. */
class Pit(
    private val kept: Store,
    private val books: Ledger,
    private val account: Sync,
    private val plays: Playbook,
    val floor: Floor,
    private val critic: PitBoss,
    private val interruptionsKept: Interruptions,
    private val reminders: Reminders,
    private val scope: CoroutineScope,
    private val reach: PhoneReach? = null,
    private val caller: Calls? = null,
) {
    /** Goes up with every change to what is kept, so the screens draw again. */
    private var changes by mutableStateOf(0)
    val store: Store
        get() {
            changes
            return kept
        }

    val ledger: Ledger
        get() {
            changes
            return books
        }

    val sync: Sync
        get() {
            changes
            return account
        }

    val playbook: Playbook
        get() {
            changes
            return plays
        }

    val boss: PitBoss
        get() {
            changes
            return critic
        }

    /** Null while there is nothing to call with. */
    val calls: Calls?
        get() {
            changes
            return caller
        }

    /** What may interrupt the trader. */
    val interruptions: InterruptionChoices
        get() {
            changes
            return interruptionsKept.choices
        }

    /** For what takes a moment. It finishes even if the trader leaves the page. */
    fun work(job: suspend () -> Unit) {
        scope.launch { job() }
    }

    var tab by mutableStateOf(Tab.today)
    /** Which part of Journal is open. */
    var part by mutableStateOf(JournalPart.Trades)
    private var now by mutableStateOf<Page>(Page.Tabs)
    /** The tab under a finger that has stayed on it, which is then shown large. */
    var heldTab by mutableStateOf<Tab?>(null)
    /** The pages under this one, oldest first. Back goes to the last of them. */
    private var under by mutableStateOf(emptyList<Page>())
    var page: Page
        get() = now
        set(value) {
            now = value
            if (value == Page.Tabs) under = emptyList()
        }

    /** Opens a page to read, on top of this one. */
    fun open(page: Page) {
        under = under + now
        now = page
    }

    fun back() {
        now = under.lastOrNull() ?: Page.Tabs
        under = under.dropLast(1)
    }

    /** What the page behind this one is called. */
    val behind: String
        get() = (now as? Page.PersonStrategies)?.name ?: nameOf(under.lastOrNull() ?: Page.Tabs)

    /** What the page that is open now is called, for a call that lies over it. */
    val here: String
        get() = floor.top?.takeIf { now == Page.Tabs }?.let(floor::name) ?: nameOf(now)

    private fun nameOf(page: Page): String =
        when (page) {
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
            Page.Notices -> "Notices"
            Page.AccountAndData -> "My account and data"
            is Page.OneStrategy -> playbook.findStrategy(page.id)?.name ?: "Strategy"
            is Page.RestOfStrategy -> "The rest of it"
            is Page.StrategyRecord -> "Trades and tests"
            is Page.Boss -> "Pit Boss"
            Page.SharedStrategies -> "Shared by others"
            is Page.PersonStrategies -> "Strategies"
            is Page.TradeDetails -> "More"
            Page.Tabs -> if (tab == Tab.journal && part == JournalPart.Strategies) part.title else tab.title
            else -> tab.title
        }

    /** Which trades Journal shows. */
    var sift by mutableStateOf(Sift())
    var day by mutableStateOf(TradingDay.at())
        private set

    /** Goes up each time the trader comes back to the app. */
    var visits by mutableStateOf(0)
        private set

    /** A day of the earlier month being read in Journal. */
    var earlier by mutableStateOf<TradingDay?>(null)

    init {
        var signed = kept.signed
        var book = books.book
        kept.changed = {
            changes++
            if (signed !== kept.signed) {
                signed = kept.signed
                account.soon()
            }
        }
        books.changed = {
            changes++
            if (book !== books.book) {
                book = books.book
                account.soon()
                critic.forgetDeletedSubjects()
                planReminders()
            }
        }
        account.changed = { changes++ }
        plays.changed = { changes++ }
        critic.changed = { changes++ }
        interruptionsKept.changed = {
            changes++
            planReminders()
        }
        plays.written = { account.soon() }
        caller?.changed = { changes++ }
        floor.blocked = { caller?.shutOut(it) }
        account.parts = listOf(PlaybookSync(plays))
        refresh()
        if (state.page is DayState.Page.NotCheckedIn) openCheckIn()
    }

    val checkIn: CheckIn
        get() = store.today(day)

    val state: DayState
        get() = DayState.of(checkIn, ledger, day)

    fun checkIn(on: TradingDay): CheckIn? = store.signed.lastOrNull { it.day == on }

    /** The day may have changed while the app was asleep. */
    fun refresh() {
        val now = TradingDay.at()
        if (now != day) {
            day = now
            show(Tab.today)
        }
        ledger.open(day)
        planReminders()
        visits++
    }

    fun chooseInterruptions(choices: InterruptionChoices) {
        interruptionsKept.choose(choices)
        work { tryQuietly { shareInterruptions() } }
    }

    /** Tells the server what it may send to this phone, if it doesn't know yet. */
    suspend fun shareInterruptions() {
        val service = floor.home?.notices ?: return
        floor.me?.let { interruptionsKept.share(service, it.id) }
    }

    /** Lets messages reach this phone while the app is closed, if someone is signed in. */
    suspend fun openReach() {
        tryQuietly { reach?.open() }
    }

    /** Google reaches this phone under a new address. */
    suspend fun moveTo(address: String) {
        tryQuietly { reach?.moveTo(address) }
    }

    fun openChat(room: String) {
        show(Tab.chats)
        floor.open(FloorPage.Chat(room))
    }

    /** The phone reminds by itself, so it has to know the days ahead, and when one is already closed. */
    private fun planReminders() {
        val isClosed = books.closing(day) != null
        reminders.plan(if (interruptions.closeTheDay) findReminderTimes(day, isClosed, Clock.now) else emptyList())
    }

    /** Opens the day that still waits to be closed, if there is one. */
    fun openClosing() {
        page = Page.Close(unclosed ?: return)
    }

    fun openCheckIn() {
        store.replace(ledger.rooms(day, checkIn.account?.name ?: store.previousPlan(day)?.account?.name))
        page = Page.CheckingIn
    }

    fun leaveCheckIn() {
        checkIn.account?.let { ledger.take(it) }
        show(Tab.today)
    }

    fun show(tab: Tab) {
        this.tab = tab
        page = Page.Tabs
        earlier = null
        floor.path.clear()
    }

    /** They chose to stop for the day. */
    fun stop() = ledger.stop(day)

    /** The walk is over, or the size is down. */
    fun carryOn() = ledger.change { it.copy(hold = null) }

    /** A day that was traded or checked in and never closed: today, or the trading day before. */
    val unclosed: TradingDay?
        get() =
            listOf(day.previous, day).lastOrNull {
                ledger.closing(it) == null && (checkIn(it) != null || ledger.trades(it).isNotEmpty())
            }

    fun erase() {
        ledger.erase()
        store.erase()
        playbook.erase()
        boss.erase()
        floor.erase()
        interruptionsKept.erase()
        show(Tab.today)
    }

    // Android may close an app in the background. This brings the trader back to the page they were on.

    @Serializable
    private data class Place(
        val tab: Tab,
        val page: Page,
        val day: TradingDay,
        val earlier: TradingDay?,
        val part: JournalPart = JournalPart.Trades,
        val under: List<Page> = emptyList(),
        val sift: Sift = Sift(),
    )

    val place: String
        get() = json.encodeToString(Place.serializer(), Place(tab, page, day, earlier, part, under, sift))

    fun restore(place: String) {
        val was =
            try {
                json.decodeFromString(Place.serializer(), place)
            } catch (_: IllegalArgumentException) {
                return
            }
        if (was.day == day) {
            tab = was.tab
            page = was.page
            earlier = was.earlier
            part = was.part
            under = was.under
            sift = was.sift
        }
    }
}

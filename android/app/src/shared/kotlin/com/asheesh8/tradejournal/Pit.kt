package com.asheesh8.tradejournal

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.notices.InterruptionChoices
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.notices.PhoneReach
import com.asheesh8.tradejournal.data.notices.findReminderTimes
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.data.strategies.Playbook
import com.asheesh8.tradejournal.data.strategies.PlaybookSync
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.floor.Floor
import com.asheesh8.tradejournal.floor.FloorPage
import com.asheesh8.tradejournal.floor.tryQuietly
import com.asheesh8.tradejournal.navigation.JournalPart
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.DayState
import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.page
import java.time.Instant
import kotlin.math.floor
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** Sets the phone to remind the trader to close the day at these times, in place of the ones it had. */
fun interface Reminders {
    fun plan(times: List<Instant>)
}

val LocalPit = staticCompositionLocalOf<Pit> { error("No pit") }

/** Where the trader is, and what the app knows. One per app. */
class Pit(
    private val kept: CheckInStore,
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
    val store: CheckInStore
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

    var tab by mutableStateOf(Tab.Today)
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
            Page.Tabs -> if (tab == Tab.Journal && part == JournalPart.Strategies) part.title else tab.title
            else -> tab.title
        }

    /** Which trades Journal shows. */
    var tradeFilter by mutableStateOf(TradeFilter())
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
        get() = DayState.of(checkIn, ledger.book, day)

    fun checkIn(on: TradingDay): CheckIn? = store.signed.lastOrNull { it.day == on }

    /** The day may have changed while the app was asleep. */
    fun refresh() {
        val now = TradingDay.at()
        if (now != day) {
            day = now
            show(Tab.Today)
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
        val service = floor.service?.notices ?: return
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
        show(Tab.Chats)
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
        checkIn.account?.let { ledger.useRoomFromCheckIn(it) }
        show(Tab.Today)
    }

    fun show(tab: Tab) {
        this.tab = tab
        page = Page.Tabs
        earlier = null
        floor.path.clear()
    }

    /** They chose to stop for the day. */
    fun stop() = ledger.stopForToday(day)

    /** The walk is over, or the size is down. */
    fun carryOn() = ledger.endHold()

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
        show(Tab.Today)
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
        val tradeFilter: TradeFilter = TradeFilter(),
    )

    val place: String
        get() = json.encodeToString(Place.serializer(), Place(tab, page, day, earlier, part, under, tradeFilter))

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
            tradeFilter = was.tradeFilter
        }
    }
}

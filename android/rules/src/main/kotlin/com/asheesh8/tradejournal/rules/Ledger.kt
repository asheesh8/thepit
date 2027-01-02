package com.asheesh8.tradejournal.rules

import java.io.File
import java.time.Duration
import java.time.Instant
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable

/**
 * Accounts, trades and closed days, kept in one file on this phone. Only [Sync] sends any of it, once the trader signs
 * in.
 */
class Ledger(private val file: File?) {
    @Serializable
    data class Book(
        val accounts: List<PropAccount> = emptyList(),
        val trades: List<Trade> = emptyList(),
        val closings: List<Closing> = emptyList(),
        val money: List<Money> = emptyList(),
        val weeks: List<WeekNote> = emptyList(),
        val hold: Hold? = null,
        /** A day the trader stopped before reaching a limit. */
        val doneDay: TradingDay? = null,
        /** How many trades there were when they stopped. */
        val doneCount: Int? = null,
        /** A day that was closed and then traded again, kept until it is closed again. */
        val reopened: Closing? = null,
        /** The last account and room the check-in handed over. */
        val taken: Taken? = null,
        /** The last account taken off the list, kept for the rest of its trading day in case it was a mistake. */
        val removedAccount: PropAccount? = null,
    ) {
        fun account(id: String?, edit: (PropAccount) -> PropAccount) =
            copy(accounts = accounts.map { if (it.id == id) edit(it) else it })
    }

    @Serializable data class Taken(val day: TradingDay, val account: Account)

    private val kept = Kept(file, Book.serializer()) { Book() }
    val book: Book
        get() = kept.value

    val saveFailed
        get() = kept.failed

    /**
     * There was no book to open, or this version couldn't read it. An empty book then says nothing about what was
     * deleted.
     */
    val unread
        get() = kept.unread

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}

    fun change(edit: (Book) -> Book) {
        kept.set(edit(book))
        changed()
    }

    fun save() {
        kept.save()
        changed()
    }

    fun erase() {
        kept.erase()
        changed()
    }

    /** Puts pieces from the account into the book. Null takes one out. */
    fun take(pieces: Map<Journal.Key, String?>) {
        fun <T> List<T>.with(kind: Journal.Kind, serializer: KSerializer<T>, key: (T) -> String): List<T> {
            val new =
                pieces
                    .filterKeys { it.kind == kind }
                    .entries
                    .associate { (piece, text) -> piece.key to text?.let { Journal.read(serializer, it) } }
            if (new.isEmpty()) return this
            val here = mapTo(HashSet()) { key(it) }
            return mapNotNull { if (key(it) in new) new[key(it)] else it } +
                new.filterKeys { it !in here }.values.filterNotNull()
        }
        val trades = book.trades.with(Journal.Kind.trade, Trade.serializer()) { it.id.lowercase() }
        change { book ->
            val next =
                book.copy(
                    accounts = book.accounts.with(Journal.Kind.account, PropAccount.serializer()) { it.id.lowercase() },
                    // Losses in a row and the day's lowest point go by the order of the trades.
                    trades = if (trades === book.trades) trades else trades.sortedBy { it.at },
                    closings =
                        book.closings
                            .with(Journal.Kind.closing, Closing.serializer()) { it.day.key }
                            .let { if (it === book.closings) it else it.sortedBy { closing -> closing.day } },
                    money = book.money.with(Journal.Kind.money, Money.serializer()) { it.id.lowercase() },
                    weeks = book.weeks.with(Journal.Kind.week, WeekNote.serializer()) { it.week.key },
                )
            if (Journal.today !in pieces) return@change next
            val today = pieces[Journal.today]?.let { Journal.read(Journal.Today.serializer(), it) } ?: Journal.Today()
            next.copy(
                hold = today.hold,
                doneDay = today.doneDay,
                doneCount = today.doneCount,
                reopened = today.reopened,
                taken = today.taken,
            )
        }
    }

    // Charts

    fun chartFile(id: String): File? = file?.parentFile?.let { File(it, "ledger-charts/$id.jpg") }

    /** Keeps a chart picture. False when it could not be read or written. */
    fun keepChart(picture: ByteArray?, id: String): Boolean {
        val file = chartFile(id)
        if (picture == null || file == null) return false
        try {
            writeWhole(file, picture)
        } catch (_: Exception) {
            return false
        }
        change { book -> book.copy(trades = book.trades.map { if (it.id == id) it.copy(hasChart = true) else it }) }
        return true
    }

    // Days

    /** Move every account on to today's trading day. */
    fun open(day: TradingDay = TradingDay.at()) = change { book ->
        book.copy(
            accounts = book.accounts.map { it.roll(day) },
            hold = book.hold?.takeIf { it.day == day },
            removedAccount = book.removedAccount?.takeIf { it.day >= day },
        )
    }

    fun trades(day: TradingDay) = book.trades.filter { it.day == day }

    fun closing(day: TradingDay) = book.closings.firstOrNull { it.day == day }

    /** Losses since the last trade that did not lose. */
    fun lossesInARow(day: TradingDay) = trades(day).takeLastWhile { it.lost }.size

    /**
     * How long they stayed away after the day's first two losses in a row. Null if that never happened, or nothing
     * followed.
     */
    fun minutesAway(day: TradingDay): Int? {
        val trades = trades(day)
        for (i in 1 until trades.size - 1) if (trades[i].lost && trades[i - 1].lost)
            return maxOf(0, Duration.between(trades[i].at, trades[i + 1].at).toMinutes().toInt())
        return null
    }

    /** What last time's self wrote for today. */
    fun noteForToday(day: TradingDay): Pair<TradingDay, String>? =
        (book.closings + listOfNotNull(book.reopened))
            .filter { it.day < day }
            .maxByOrNull { it.day }
            ?.takeIf { it.note.isNotEmpty() }
            ?.let { it.day to it.note }

    // Changes

    fun accountNamed(name: String) = book.accounts.firstOrNull { it.name == name }

    fun account(id: String?) = book.accounts.firstOrNull { it.id == id }

    /**
     * Gives an account a new name everywhere the book mentions it. Fees, payouts and the check-in's room point to their
     * account by name, so they have to move with it.
     */
    fun renameAccount(id: String, newName: String) {
        val oldName = account(id)?.name ?: return
        change { book ->
            val taken = book.taken
            val takenFromThisAccount = taken?.account?.name == oldName
            book.copy(
                accounts = book.accounts.map { if (it.id == id) it.copy(name = newName) else it },
                money = book.money.map { if (it.account == oldName) it.copy(account = newName) else it },
                taken = if (takenFromThisAccount) taken?.copy(account = taken.account.copy(name = newName)) else taken,
            )
        }
    }

    /** Its trades stay in the journal. */
    fun removeAccount(id: String) = change { book ->
        book.copy(
            accounts = book.accounts.filter { it.id != id },
            removedAccount = book.accounts.firstOrNull { it.id == id } ?: book.removedAccount,
        )
    }

    /** The account that can still be brought back. Null once another one has its name. */
    val returnableAccount: PropAccount?
        get() = book.removedAccount?.takeIf { accountNamed(it.name) == null }

    /** Puts it back as it was. Its trades still know it, because it keeps its id. */
    fun bringBackAccount() {
        val account = returnableAccount ?: return
        change { it.copy(accounts = it.accounts + account, removedAccount = null) }
    }

    fun add(trade: Trade, promise: Promise?, now: Instant = Clock.now) {
        open(trade.day)
        change { book ->
            // A trade after the close opens the day again. What was written comes back at the next close.
            val closed = book.closings.firstOrNull { it.day == trade.day }
            book
                .copy(
                    closings = book.closings.filter { it !== closed },
                    reopened = closed ?: book.reopened,
                    trades = book.trades + trade,
                )
                .account(trade.account) { it.traded(trade.result) }
        }
        if (!trade.lost) return
        val reason =
            if (lossesInARow(trade.day) >= 2) HoldReason.twoLosses
            else if (trade.want == Want.moneyBack) HoldReason.moneyBack else return
        // A day their own promise already ended stays ended.
        book.hold?.let { if (it.day == trade.day && it.signed && it.promise == Promise.stopForDay) return }
        // They signed that two losses end the day. Wanting the money back after one only brings the walk.
        val kept =
            if (reason == HoldReason.moneyBack && promise == Promise.stopForDay) Promise.walkAway
            else promise ?: Promise.walkAway
        change { it.copy(hold = Hold(trade.day, kept, reason, promise != null, now.plusSeconds(15 * 60))) }
    }

    private fun editTrade(id: String, edit: (Trade) -> Trade) = change { book ->
        book.copy(trades = book.trades.map { if (it.id == id) edit(it) else it })
    }

    fun writeNote(tradeId: String, note: String) = editTrade(tradeId) { it.copy(note = note) }

    /** Says which strategy a trade was of. Null for none of them. */
    fun linkTrade(tradeId: String, strategy: String?) = editTrade(tradeId) { it.copy(strategy = strategy) }

    fun writeDetails(tradeId: String, details: TradeDetails) =
        editTrade(tradeId) { it.copy(details = details.takeIf { !details.isEmpty }) }

    /** Takes a trade back out, and out of its account unless the balance was typed since. */
    fun remove(trade: Trade) {
        chartFile(trade.id)?.delete()
        change { book ->
            val trades = book.trades.filter { it.id != trade.id }
            val left = trades.filter { it.day == trade.day }
            var next = book.copy(trades = trades).takeBack(trade)
            // The reason for the walk may have been the mistake.
            val hold = next.hold
            if (hold != null && hold.day == trade.day) {
                val stands =
                    if (hold.reason == HoldReason.twoLosses) left.zipWithNext().any { (a, b) -> a.lost && b.lost }
                    else left.any { it.want == Want.moneyBack }
                if (!stands) next = next.copy(hold = null)
            }
            val closed = next.reopened
            if (closed != null && closed.day == trade.day && left.size <= (closed.count ?: 0))
                next = next.copy(closings = next.closings + closed, reopened = null)
            next.copy(
                closings =
                    next.closings.map {
                        if (it.day == trade.day && it.stop != null) it.copy(logged = Closing.broken(left, it.stop))
                        else it
                    }
            )
        }
    }

    fun update(account: String, edit: (PropAccount) -> PropAccount) = change { it.account(account, edit) }

    fun close(closing: Closing) = change { book ->
        book.copy(
            closings = book.closings.filter { it.day != closing.day } + closing,
            reopened = book.reopened?.takeIf { it.day != closing.day },
            hold = null,
        )
    }

    /** They chose to stop for the day. */
    fun stop(day: TradingDay) {
        val count = trades(day).size
        change { it.copy(hold = null, doneDay = day, doneCount = count) }
    }

    fun add(money: Money) = change { book ->
        val id = book.accounts.firstOrNull { it.name == money.account }?.id
        book.copy(money = book.money + money).let { next ->
            if (money.kind == MoneyKind.payout && id != null) next.account(id) { it.paidOut(money.amount) } else next
        }
    }

    fun remove(money: Money) = change { book ->
        val id = book.accounts.firstOrNull { it.name == money.account }?.id
        book.copy(money = book.money.filter { it.id != money.id }).let { next ->
            if (money.kind == MoneyKind.payout && id != null) next.account(id) { it.traded(money.amount) } else next
        }
    }

    /** The check-in asks for one account and its room. Keep both sides saying the same number. */
    fun take(told: Account, now: Instant = Clock.now) {
        val today = TradingDay.at(now)
        val taken = Taken(today, told)
        open(today)
        // Reading the check-in again says nothing new. Taking the morning's room twice would erase the day's losses.
        if (book.taken == taken) return
        val known = accountNamed(told.name)
        change { it.copy(taken = taken) }
        if (known == null) change { it.copy(accounts = it.accounts + PropAccount.told(told.name, told.room, now)) }
        else if (known.room(today) != told.room) update(known.id) { it.typeRoom(told.room, now) }
    }

    /** Accounts the check-in can fill in, the last one used first. */
    fun rooms(day: TradingDay, last: String?): List<Account> =
        book.accounts
            .mapNotNull { account ->
                account.room(day)?.takeIf { it > 0 && !account.failed }?.let { Account(account.name, it) }
            }
            .sortedBy { it.name != last }
}

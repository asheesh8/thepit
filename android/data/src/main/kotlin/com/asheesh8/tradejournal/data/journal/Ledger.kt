package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.data.sync.SyncedItems
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.LedgerBook
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.moveTrades
import java.io.File
import java.time.Instant
import kotlinx.serialization.KSerializer

/**
 * Accounts, trades and closed days, kept in one file on this phone. Only [Sync] sends any of it, once the trader signs
 * in.
 */
class Ledger(private val file: File?) {
    private val kept = SavedFile(file, LedgerBook.serializer()) { LedgerBook() }
    val book: LedgerBook
        get() = kept.value

    val saveFailed
        get() = kept.failed

    /**
     * There was no book to open, or this version couldn't read it. An empty book then says nothing about what was
     * deleted.
     */
    val hasNoReadableBook
        get() = kept.hasNothingReadable

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}

    fun change(edit: (LedgerBook) -> LedgerBook) {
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
    fun apply(pieces: Map<SyncedItems.Key, String?>) {
        fun <T> List<T>.with(kind: SyncedItems.Kind, serializer: KSerializer<T>, key: (T) -> String): List<T> {
            val new =
                pieces
                    .filterKeys { it.kind == kind }
                    .entries
                    .associate { (piece, text) -> piece.key to text?.let { SyncedItems.read(serializer, it) } }
            if (new.isEmpty()) return this
            val here = mapTo(HashSet()) { key(it) }
            return mapNotNull { if (key(it) in new) new[key(it)] else it } +
                new.filterKeys { it !in here }.values.filterNotNull()
        }
        val trades = book.trades.with(SyncedItems.Kind.Trade, Trade.serializer()) { it.id.lowercase() }
        change { book ->
            val next =
                book.copy(
                    accounts =
                        book.accounts.with(SyncedItems.Kind.Account, PropAccount.serializer()) { it.id.lowercase() },
                    // Losses in a row and the day's lowest point go by the order of the trades.
                    trades = if (trades === book.trades) trades else trades.sortedBy { it.at },
                    closings =
                        book.closings
                            .with(SyncedItems.Kind.Closing, Closing.serializer()) { it.day.key }
                            .let { if (it === book.closings) it else it.sortedBy { closing -> closing.day } },
                    money = book.money.with(SyncedItems.Kind.Money, Money.serializer()) { it.id.lowercase() },
                    weeks = book.weeks.with(SyncedItems.Kind.Week, WeekNote.serializer()) { it.week.key },
                )
            if (SyncedItems.today !in pieces) return@change next
            val today =
                pieces[SyncedItems.today]?.let { SyncedItems.read(SyncedItems.Today.serializer(), it) }
                    ?: SyncedItems.Today()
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
        change { it.markChart(id) }
        return true
    }

    // Reading

    fun trades(day: TradingDay) = book.trades(day)

    fun closing(day: TradingDay) = book.closing(day)

    fun lossesInARow(day: TradingDay) = book.lossesInARow(day)

    fun minutesAway(day: TradingDay) = book.minutesAway(day)

    fun noteForToday(day: TradingDay) = book.noteForToday(day)

    fun accountNamed(name: String) = book.accountNamed(name)

    fun account(id: String?) = book.account(id)

    fun freeName(like: String) = book.freeName(like)

    fun rooms(day: TradingDay, last: String?) = book.rooms(day, last)

    val returnableAccount
        get() = book.returnableAccount

    // Changes. What each one does to the rest of the journal is in LedgerBook. Here it is saved.

    fun open(day: TradingDay = TradingDay.at()) = change { it.open(day) }

    fun stopForToday(day: TradingDay) = change { it.stopForToday(day) }

    fun endHold() = change { it.endHold() }

    fun close(closing: Closing) = change { it.close(closing) }

    fun keep(note: WeekNote) = change { it.keep(note) }

    fun add(trade: Trade, promise: Promise?, now: Instant = Clock.now) = change { it.add(trade, promise, now) }

    fun writeNote(tradeId: String, note: String) = change { it.writeNote(tradeId, note) }

    fun writeDetails(tradeId: String, details: TradeDetails) = change { it.writeDetails(tradeId, details) }

    fun linkTrade(tradeId: String, strategy: String?) = change { it.linkTrade(tradeId, strategy) }

    fun moveTrades(trades: List<Trade>, newAccount: String?) = change { it.moveTrades(trades, newAccount) }

    fun remove(trade: Trade) {
        chartFile(trade.id)?.delete()
        change { it.remove(trade) }
    }

    fun add(account: PropAccount) = change { it.add(account) }

    fun update(accountId: String, edit: (PropAccount) -> PropAccount) = change { it.update(accountId, edit) }

    fun typeBalance(accountId: String, balance: Int, closed: Boolean, checkIn: CheckIn) = change {
        it.typeBalance(accountId, balance, closed, checkIn)
    }

    fun renameAccount(id: String, newName: String) = change { it.renameAccount(id, newName) }

    fun removeAccount(id: String) = change { it.removeAccount(id) }

    fun bringBackAccount() = change { it.bringBackAccount() }

    fun useRoomFromCheckIn(told: Account, now: Instant = Clock.now) = change { it.useRoomFromCheckIn(told, now) }

    fun add(money: Money) = change { it.add(money) }

    fun remove(money: Money) = change { it.remove(money) }
}

package com.asheesh8.tradejournal.data.journal

import com.asheesh8.tradejournal.data.sync.SyncedItems
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.TradingDay
import java.io.File
import kotlinx.serialization.Serializable

/** Keeps check-ins on this phone. They are only sent to ThePit if the trader turns that on. */
class CheckInStore(file: File?) {
    @Serializable
    internal data class Saved(
        val draft: CheckIn? = null,
        val signed: List<CheckIn> = emptyList(),
        val accounts: List<Account> = emptyList(),
        val habit: Habit? = null,
        val why: String? = null,
    )

    private val kept = SavedFile(file, Saved.serializer()) { Saved() }
    private var saved: Saved
        get() = kept.value
        set(value) {
            kept.set(value)
            changed()
        }

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}
    val saveFailed
        get() = kept.failed

    fun save() {
        kept.save()
        changed()
    }

    /** Today's check-in. An unfinished one from an earlier trading day is dropped. */
    fun today(day: TradingDay = TradingDay.at()): CheckIn =
        saved.draft?.takeIf { it.day == day }
            ?: saved.signed.lastOrNull()?.takeIf { it.day == day }
            ?: CheckIn(day, habit = saved.habit, entryMinutes = saved.signed.lastOrNull()?.entryMinutes ?: 5)

    /** The last signed check-in from before [day]. */
    fun previous(day: TradingDay) = saved.signed.lastOrNull { it.day != day }

    /** The last signed check-in before [day] with a trade planned, for filling in yesterday's answers. */
    fun previousPlan(day: TradingDay) = saved.signed.lastOrNull { it.day != day && !it.notTrading }

    /** The habit to ask about, chosen in preferences. Changing it also changes today's unfinished check-in. */
    var habit: Habit?
        get() = saved.habit
        set(value) {
            val draft = saved.draft?.let { if (it.habit == value) it else it.copy(habit = value, habitAnswer = null) }
            saved = saved.copy(habit = value, draft = draft)
        }

    /** Why they trade, in their own words. It stays on this phone until they put it on their page. */
    var why: String?
        get() = saved.why
        set(value) {
            saved = saved.copy(why = value)
        }

    /** Every signed check-in, oldest first. */
    val signed
        get() = saved.signed

    val accounts
        get() = saved.accounts

    fun keep(checkIn: CheckIn) {
        val account = checkIn.account
        val accounts =
            if (account == null) saved.accounts else listOf(account) + saved.accounts.filter { it.name != account.name }
        saved = saved.copy(draft = checkIn, accounts = accounts)
    }

    fun sign(checkIn: CheckIn) {
        saved = saved.copy(signed = saved.signed.filter { it.day != checkIn.day } + checkIn, draft = null)
    }

    /** Today's check-in keeps pointing at an account that got a new name. */
    fun rename(old: String, new: String) {
        fun Account.renamed() = if (name == old) copy(name = new) else this
        fun CheckIn.renamed() = copy(account = account?.renamed())
        saved =
            saved.copy(
                draft = saved.draft?.renamed(),
                signed = saved.signed.map { it.renamed() },
                accounts = saved.accounts.map { it.renamed() },
            )
    }

    /** Signed check-ins from the trader's other phone. Null takes one out. */
    fun apply(pieces: Map<SyncedItems.Key, String?>) {
        val checkIns = pieces.filterKeys { it.kind == SyncedItems.Kind.CheckIn }
        if (checkIns.isEmpty()) return
        val new = checkIns.values.mapNotNull { text -> text?.let { SyncedItems.read(CheckIn.serializer(), it) } }
        saved =
            saved.copy(
                signed =
                    (saved.signed.filter { SyncedItems.Key(SyncedItems.Kind.CheckIn, it.day.key) !in checkIns } + new)
                        .sortedBy { it.day },
                draft = saved.draft?.takeIf { draft -> new.none { it.day == draft.day } },
            )
    }

    /** The accounts screen is the owner of this list; the check-in only reads it. */
    fun replace(accounts: List<Account>) {
        saved = saved.copy(accounts = accounts)
    }

    fun erase() {
        kept.erase()
        changed()
    }
}

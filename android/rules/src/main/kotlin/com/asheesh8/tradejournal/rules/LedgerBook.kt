package com.asheesh8.tradejournal.rules

import java.time.Duration
import java.time.Instant
import kotlinx.serialization.Serializable

/**
 * Everything in the journal, and the rules for what each change does to the rest of it. A change gives a new book back
 * and leaves the old one as it was. [Ledger] keeps the newest in a file.
 */
@Serializable
data class LedgerBook(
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
    @Serializable data class Taken(val day: TradingDay, val account: Account)

    // Reading

    fun trades(day: TradingDay) = trades.filter { it.day == day }

    fun closing(day: TradingDay) = closings.firstOrNull { it.day == day }

    /** Losses since the last trade that did not lose. */
    fun lossesInARow(day: TradingDay) = trades(day).takeLastWhile { it.lost }.size

    /**
     * How long they stayed away after the day's first two losses in a row. Null if that never happened, or nothing
     * followed.
     */
    fun minutesAway(day: TradingDay): Int? {
        val trades = trades(day)
        val secondLoss = (1 until trades.size - 1).firstOrNull { trades[it].lost && trades[it - 1].lost } ?: return null
        val away = Duration.between(trades[secondLoss].at, trades[secondLoss + 1].at)
        return maxOf(0, away.toMinutes().toInt())
    }

    /** What last time's self wrote for today. */
    fun noteForToday(day: TradingDay): Pair<TradingDay, String>? {
        val lastClosing = (closings + listOfNotNull(reopened)).filter { it.day < day }.maxByOrNull { it.day }
        if (lastClosing == null || lastClosing.note.isEmpty()) return null
        return lastClosing.day to lastClosing.note
    }

    fun accountNamed(name: String) = accounts.firstOrNull { it.name == name }

    fun account(id: String?) = accounts.firstOrNull { it.id == id }

    /** Accounts go by their names, so a second one with the same name becomes "Apex 50K #2". */
    fun freeName(like: String): String {
        if (accountNamed(like) == null) return like
        return generateSequence(2) { it + 1 }.map { "$like #$it" }.first { accountNamed(it) == null }
    }

    /** The account that can still be brought back. Null once another one has its name. */
    val returnableAccount: PropAccount?
        get() = removedAccount?.takeIf { accountNamed(it.name) == null }

    /** Accounts the check-in can fill in, the last one used first. */
    fun rooms(day: TradingDay, last: String?): List<Account> =
        accounts
            .filter { !it.failed }
            .mapNotNull { account -> account.room(day)?.let { Account(account.name, it) } }
            .filter { it.room > 0 }
            .sortedBy { it.name != last }

    // Days

    /** Moves every account on to today's trading day. */
    fun open(day: TradingDay) =
        copy(
            accounts = accounts.map { it.roll(day) },
            hold = hold?.takeIf { it.day == day },
            removedAccount = removedAccount?.takeIf { it.day >= day },
        )

    /** They chose to stop. A trade after this is told apart by the count. */
    fun stopForToday(day: TradingDay) = copy(hold = null, doneDay = day, doneCount = trades(day).size)

    /** The walk is over, or they chose to go on without it. */
    fun endHold() = copy(hold = null)

    fun close(closing: Closing) =
        copy(
            closings = closings.filter { it.day != closing.day } + closing,
            reopened = reopened?.takeIf { it.day != closing.day },
            hold = null,
        )

    /** The week's one thing to change, in place of what was written for that week before. */
    fun keep(note: WeekNote) = copy(weeks = weeks.filter { it.week != note.week } + note)

    // Trades

    fun add(trade: Trade, promise: Promise?, now: Instant = Clock.now): LedgerBook {
        val today = open(trade.day)
        // A trade after the close opens the day again. What was written comes back at the next close.
        val closed = today.closing(trade.day)
        return today
            .copy(
                closings = today.closings.filter { it !== closed },
                reopened = closed ?: today.reopened,
                trades = today.trades + trade,
            )
            .update(trade.account) { it.traded(trade.result) }
            .holdAfter(trade, promise, now)
    }

    /** Two losses in a row, or wanting the money back, bring the promise of that morning. */
    private fun holdAfter(trade: Trade, promise: Promise?, now: Instant): LedgerBook {
        if (!trade.lost) return this
        val reason =
            when {
                lossesInARow(trade.day) >= 2 -> HoldReason.TwoLosses
                trade.want == Want.MoneyBack -> HoldReason.MoneyBack
                else -> return this
            }
        // A day their own promise already ended stays ended.
        val hasEnded = hold != null && hold.day == trade.day && hold.signed && hold.promise == Promise.StopForDay
        if (hasEnded) return this
        // They signed that two losses end the day. Wanting the money back after one only brings the walk.
        val isTooSoonToStop = reason == HoldReason.MoneyBack && promise == Promise.StopForDay
        val kept = if (promise == null || isTooSoonToStop) Promise.WalkAway else promise
        val until = now.plusSeconds(CheckIn.walkMinutes * 60)
        return copy(hold = Hold(trade.day, kept, reason, signed = promise != null, until))
    }

    fun writeNote(tradeId: String, note: String) = editTrade(tradeId) { it.copy(note = note.trim()) }

    fun writeDetails(tradeId: String, details: TradeDetails) =
        editTrade(tradeId) { it.copy(details = details.takeIf { !details.isEmpty }) }

    /** Says which strategy a trade was of. Null for none of them. */
    fun linkTrade(tradeId: String, strategy: String?) = editTrade(tradeId) { it.copy(strategy = strategy) }

    fun markChart(tradeId: String) = editTrade(tradeId) { it.copy(hasChart = true) }

    private fun editTrade(id: String, edit: (Trade) -> Trade) =
        copy(trades = trades.map { if (it.id == id) edit(it) else it })

    /** Takes a trade back out, and out of its account unless the balance was typed since. */
    fun remove(trade: Trade) =
        copy(trades = trades.filter { it.id != trade.id })
            .takeBack(trade)
            .endHoldWithoutReason(trade.day)
            .closeAgainIfNothingWasAdded(trade.day)
            .checkLimitsAgain(trade.day)

    /** The reason for the walk may have been the mistake. */
    private fun endHoldWithoutReason(day: TradingDay): LedgerBook {
        if (hold == null || hold.day != day) return this
        val left = trades(day)
        val stillHolds =
            when (hold.reason) {
                HoldReason.TwoLosses -> left.zipWithNext().any { (first, second) -> first.lost && second.lost }
                HoldReason.MoneyBack -> left.any { it.want == Want.MoneyBack }
            }
        return if (stillHolds) this else endHold()
    }

    /** The trade that opened a closed day again may have been the mistake. */
    private fun closeAgainIfNothingWasAdded(day: TradingDay): LedgerBook {
        val closed = reopened
        if (closed == null || closed.day != day || trades(day).size > (closed.count ?: 0)) return this
        return copy(closings = closings + closed, reopened = null)
    }

    private fun checkLimitsAgain(day: TradingDay): LedgerBook {
        val left = trades(day)
        return copy(
            closings =
                closings.map {
                    if (it.day == day && it.stop != null) it.copy(logged = Closing.broken(left, it.stop)) else it
                }
        )
    }

    // Accounts

    fun add(account: PropAccount) = copy(accounts = accounts + account)

    fun update(accountId: String?, edit: (PropAccount) -> PropAccount) =
        copy(accounts = accounts.map { if (it.id == accountId) edit(it) else it })

    /** The balance the firm shows now. [closed] when it is the day's last one. */
    fun typeBalance(accountId: String, balance: Int, closed: Boolean, checkIn: CheckIn): LedgerBook {
        val account = account(accountId) ?: return this
        // The signed check-in, or a trade today, already said what this account had. Any extra drop is from today.
        val isFromCheckIn = checkIn.account?.name == account.name
        val wasTradedToday = trades(checkIn.day).any { it.account == accountId }
        val isFromToday = checkIn.signedAt != null && (isFromCheckIn || wasTradedToday)
        return update(accountId) { it.typeBalance(balance, closed, counts = isFromToday) }
    }

    /**
     * Gives an account a new name everywhere the book mentions it. Fees, payouts and the check-in's room point to their
     * account by name, so they have to move with it.
     */
    fun renameAccount(id: String, newName: String): LedgerBook {
        val oldName = account(id)?.name ?: return this
        val takenFromThisAccount = taken?.takeIf { it.account.name == oldName }
        return update(id) { it.copy(name = newName) }
            .copy(
                money = money.map { if (it.account == oldName) it.copy(account = newName) else it },
                taken = takenFromThisAccount?.let { it.copy(account = it.account.copy(name = newName)) } ?: taken,
            )
    }

    /** Takes an account off the list. Its trades stay, and it can be brought back until the next session. */
    fun removeAccount(id: String) =
        copy(accounts = accounts.filter { it.id != id }, removedAccount = account(id) ?: removedAccount)

    /** Puts it back as it was. Its trades still know it, because it keeps its id. */
    fun bringBackAccount(): LedgerBook {
        val account = returnableAccount ?: return this
        return add(account).copy(removedAccount = null)
    }

    /** The check-in asks for one account and its room. Keep both sides saying the same number. */
    fun useRoomFromCheckIn(told: Account, now: Instant = Clock.now): LedgerBook {
        val day = TradingDay.at(now)
        val latest = Taken(day, told)
        val today = open(day)
        // Reading the check-in again says nothing new. Taking the morning's room twice would erase the day's losses.
        if (taken == latest) return today
        val next = today.copy(taken = latest)
        val known = next.accountNamed(told.name) ?: return next.add(PropAccount.told(told.name, told.room, now))
        if (known.room(day) == told.room) return next
        return next.update(known.id) { it.typeRoom(told.room, now) }
    }

    // Money

    fun add(entry: Money): LedgerBook {
        val next = copy(money = money + entry)
        return if (entry.kind == MoneyKind.Payout) next.updateAccountOf(entry) { it.paidOut(entry.amount) } else next
    }

    fun remove(entry: Money): LedgerBook {
        val next = copy(money = money.filter { it.id != entry.id })
        return if (entry.kind == MoneyKind.Payout) next.updateAccountOf(entry) { it.traded(entry.amount) } else next
    }

    private fun updateAccountOf(entry: Money, edit: (PropAccount) -> PropAccount): LedgerBook {
        val account = accountNamed(entry.account) ?: return this
        return update(account.id, edit)
    }
}

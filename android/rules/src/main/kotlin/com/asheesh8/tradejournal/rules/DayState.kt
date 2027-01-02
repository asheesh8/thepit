package com.asheesh8.tradejournal.rules

import kotlin.math.abs

enum class Why {
    Loss,
    Trades,
    Account,
    Chose,
    /** They signed that two losses in a row end the day. */
    Promised,
    /** They chose to stop, and then traded. */
    Again,
    /** They signed that they wouldn't trade, and did. */
    NoTrade,
    /** They closed the day, and then traded. */
    Reopened,
}

/** What today allows, worked out from the signed check-in, the trades and the account. */
data class DayState(
    val page: Page,
    /** Dollars that can still be lost today. */
    val left: Int = 0,
    val tradesLeft: Int = 0,
    /** Which limit is the nearest one. */
    val nearest: Nearest = Nearest.Stop,
    val net: Int = 0,
    /** What the accounts lost today that isn't in the log, as zero or less. */
    val unlogged: Int = 0,
    /** The most the day was down. */
    val low: Int = 0,
    val count: Int = 0,
    val account: PropAccount? = null,
) {
    sealed interface Page {
        data class NotCheckedIn(val started: Boolean) : Page

        data object NotTrading : Page

        data class Holding(val hold: Hold) : Page

        data object Open : Page

        data class Stopped(val why: Why) : Page

        data object Closed : Page
    }

    enum class Nearest {
        Stop,
        Account,
        Daily,
    }

    /** Why the number is lower than the log explains. */
    val missing: String?
        get() =
            if (unlogged < 0)
                "A balance I typed fell ${abs(unlogged).dollars} more than my log shows, so I count that too."
            else null

    companion object {
        fun of(checkIn: CheckIn, book: LedgerBook, day: TradingDay): DayState {
            val trades = book.trades(day)
            val base = DayState(Page.Open, net = trades.net, low = trades.low, count = trades.size)
            if (book.closing(day) != null) return base.copy(page = Page.Closed)
            if (checkIn.signedAt == null)
                return base.copy(page = findPageBeforeSigning(checkIn, book, day, trades.size))

            val main = checkIn.account?.let { book.accountNamed(it.name) }
            // The account from the morning, and any other one traded today.
            val used =
                listOfNotNull(main) +
                    book.accounts.filter { other -> other.id != main?.id && trades.any { it.account == other.id } }
            val unlogged = used.sumOf { it.unlogged ?: 0 }
            val stop = checkIn.stop?.let { findRoomInStop(it, trades, unlogged) } ?: 0
            val room = findLeastRoom(Room(stop, Nearest.Stop, main), used, trades, day)
            val state =
                base.copy(
                    left = maxOf(0, room.left),
                    tradesLeft = maxOf(0, (checkIn.stop?.trades ?: 0) - base.count),
                    nearest = room.nearest,
                    unlogged = unlogged,
                    account = room.account,
                )
            val failed = used.firstOrNull { it.failed }
            if (failed != null) return state.copy(page = Page.Stopped(Why.Account), account = failed)
            return state.copy(page = state.findPage(checkIn, book, day))
        }

        private fun findPageBeforeSigning(checkIn: CheckIn, book: LedgerBook, day: TradingDay, count: Int): Page {
            val hold = book.hold
            return when {
                book.reopened?.day == day -> Page.Stopped(Why.Reopened)
                book.doneDay == day -> Page.Stopped(findWhyDone(book, count))
                hold != null -> Page.Holding(hold)
                else -> Page.NotCheckedIn(started = checkIn.sleep != null)
            }
        }

        private fun findWhyDone(book: LedgerBook, count: Int): Why {
            val countThen = book.doneCount
            return if (countThen != null && count > countThen) Why.Again else Why.Chose
        }

        /** A win never buys a bigger loss, and never reopens a day that reached its stop. */
        private fun findRoomInStop(stop: Stop, trades: List<Trade>, unlogged: Int) =
            if (trades.low <= -stop.loss) 0 else minOf(stop.loss, stop.loss + trades.net + unlogged)

        /** An account or its firm's daily limit can be nearer than the trader's own [stop]. */
        private fun findLeastRoom(stop: Room, used: List<PropAccount>, trades: List<Trade>, day: TradingDay): Room {
            val rooms = used.flatMap { account ->
                val daily = account.dailyLoss?.let { findRoomInDailyLimit(it, account, trades) }
                listOfNotNull(
                    account.room(day)?.let { Room(it, Nearest.Account, account) },
                    daily?.let { Room(it, Nearest.Daily, account) },
                )
            }
            // Of two that are equally near, the first one says why.
            return (listOf(stop) + rooms).minBy { it.left }
        }

        private fun findRoomInDailyLimit(daily: Int, account: PropAccount, trades: List<Trade>): Int {
            val own = trades.filter { it.account == account.id }
            return if (own.low <= -daily) 0 else daily + minOf(0, own.net + (account.unlogged ?: 0))
        }
    }

    /** What can still be lost under one limit. */
    private class Room(val left: Int, val nearest: Nearest, val account: PropAccount?)

    /** The page of a signed day, when no account has failed. */
    private fun findPage(checkIn: CheckIn, book: LedgerBook, day: TradingDay): Page {
        val hold = book.hold
        return when {
            checkIn.notTrading -> if (count == 0) Page.NotTrading else Page.Stopped(Why.NoTrade)
            left == 0 -> Page.Stopped(if (nearest == Nearest.Account) Why.Account else Why.Loss)
            tradesLeft == 0 -> Page.Stopped(Why.Trades)
            book.reopened?.day == day -> Page.Stopped(Why.Reopened)
            book.doneDay == day -> Page.Stopped(findWhyDone(book, count))
            hold == null -> Page.Open
            hold.promise == Promise.StopForDay && hold.signed -> Page.Stopped(Why.Promised)
            else -> Page.Holding(hold)
        }
    }
}

package com.asheesh8.tradejournal.rules

import kotlin.math.abs

enum class Why {
    loss,
    trades,
    account,
    chose,
    /** They signed that two losses in a row end the day. */
    promised,
    /** They chose to stop, and then traded. */
    again,
    /** They signed that they wouldn't trade, and did. */
    noTrade,
    /** They closed the day, and then traded. */
    reopened,
}

/** What today allows, worked out from the signed check-in, the trades and the account. */
data class DayState(
    val page: Page,
    /** Dollars that can still be lost today. */
    val left: Int = 0,
    val tradesLeft: Int = 0,
    /** Which limit is the nearest one. */
    val nearest: Nearest = Nearest.stop,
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
        stop,
        account,
        daily,
    }

    /** Why the number is lower than the log explains. */
    val missing: String?
        get() =
            if (unlogged < 0)
                "A balance I typed fell ${abs(unlogged).dollars} more than my log shows, so I count that too."
            else null

    companion object {
        fun of(checkIn: CheckIn, ledger: Ledger, day: TradingDay): DayState {
            val book = ledger.book
            val trades = ledger.trades(day)
            val base = DayState(Page.Open, net = trades.net, low = trades.low, count = trades.size)
            if (ledger.closing(day) != null) return base.copy(page = Page.Closed)
            val reopened = book.reopened?.day == day
            val done = book.doneDay == day
            val stopped = Page.Stopped(if (book.doneCount?.let { base.count > it } == true) Why.again else Why.chose)
            if (checkIn.signedAt == null)
                return base.copy(
                    page =
                        if (reopened) Page.Stopped(Why.reopened)
                        else if (done) stopped
                        else book.hold?.let { Page.Holding(it) } ?: Page.NotCheckedIn(checkIn.sleep != null)
                )
            val main = checkIn.account?.let { ledger.accountNamed(it.name) }
            var account = main
            // The account from the morning, and any other one traded today.
            val used =
                listOfNotNull(main) +
                    book.accounts.filter { other -> other.id != main?.id && trades.any { it.account == other.id } }
            val unlogged = used.sumOf { it.unlogged ?: 0 }
            var left = 0
            var tradesLeft = 0
            var nearest = Nearest.stop
            checkIn.stop?.let { stop ->
                // A win never buys a bigger loss, and never reopens a day that reached its stop.
                left = if (base.low <= -stop.loss) 0 else minOf(stop.loss, stop.loss + base.net + unlogged)
                tradesLeft = stop.trades - base.count
            }
            for (one in used) {
                one.room(day)?.let {
                    if (it < left) {
                        left = it
                        nearest = Nearest.account
                        account = one
                    }
                }
                one.dailyLoss?.let { daily ->
                    val own = trades.filter { it.account == one.id }
                    val rest = if (own.low <= -daily) 0 else daily + minOf(0, own.net + (one.unlogged ?: 0))
                    if (rest < left) {
                        left = rest
                        nearest = Nearest.daily
                        account = one
                    }
                }
            }
            left = maxOf(0, left)
            tradesLeft = maxOf(0, tradesLeft)
            val failed = used.firstOrNull { it.failed }
            val hold = book.hold
            val page =
                when {
                    failed != null -> {
                        account = failed
                        Page.Stopped(Why.account)
                    }
                    checkIn.notTrading -> if (base.count == 0) Page.NotTrading else Page.Stopped(Why.noTrade)
                    left == 0 -> Page.Stopped(if (nearest == Nearest.account) Why.account else Why.loss)
                    tradesLeft == 0 -> Page.Stopped(Why.trades)
                    reopened -> Page.Stopped(Why.reopened)
                    done -> stopped
                    hold != null ->
                        if (hold.promise == Promise.stopForDay && hold.signed) Page.Stopped(Why.promised)
                        else Page.Holding(hold)
                    else -> Page.Open
                }
            return base.copy(
                page = page,
                left = left,
                tradesLeft = tradesLeft,
                nearest = nearest,
                unlogged = unlogged,
                account = account,
            )
        }
    }
}

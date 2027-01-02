package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** How a firm's limit moves as the balance grows. */
@Serializable
enum class LimitRule(val label: String) {
    @SerialName("highestClose") HighestClose("follows my highest close"),
    @SerialName("highestBalance") HighestBalance("follows my highest balance"),
    @SerialName("fixed") Fixed("never moves"),
    @SerialName("unknown") Unknown("I don’t know");

    val follows
        get() = this == HighestClose || this == HighestBalance
}

/**
 * A prop account, and the sums that say how many dollars are left before it fails.
 *
 * The limit sits [maxLoss] under [mark]. For accounts that trail, [mark] is the highest close, or the highest balance
 * including open profit. For accounts that never move, it is the starting balance. [lock] is where the limit stops
 * rising. When the rule is unknown there is no limit and no room, only what the trader typed today.
 */
@Serializable
data class PropAccount(
    val id: String = newId(),
    val name: String,
    val start: Int,
    val maxLoss: Int,
    val rule: LimitRule,
    val lock: Int? = null,
    val target: Int? = null,
    val dailyLoss: Int? = null,
    /** Where the limit goes after a payout, for firms that reset it. */
    val lineAfterPayout: Int? = null,
    /** When the firm's rules were read, if they were filled in from the firm's own pages. */
    val rulesChecked: String? = null,
    val balance: Int,
    val mark: Int,
    /** The trading day the balance belongs to, and when it was typed. */
    val day: TradingDay,
    @Serializable(Time::class) val typedAt: Instant,
    /** Dollars left as typed by the trader, for accounts with no known rule. */
    val told: Int? = null,
    /** A logged trade took it to its limit. Winning some back doesn't undo that; only the firm's own number does. */
    val reached: Boolean? = null,
    /** How much further today's typed balance fell than the log explains, as zero or less. */
    val unlogged: Int? = null,
) {
    /** 50 for a 50K account. An account without a starting balance can still say it in its name: "Lucid 25K". */
    val sizeInThousands: Int?
        get() = if (start >= 1_000) start / 1_000 else sizeInName?.groupValues?.get(1)?.toIntOrNull()

    /** The name where the size already stands beside it: "Topstep Combine" for "Topstep 50K Combine". */
    val nameWithoutSize: String
        get() {
            val size = sizeInName ?: return name
            if (size.groupValues[1].toIntOrNull() != sizeInThousands) return name
            val rest = name.removeRange(size.range).replace(Regex("\\s+"), " ").trim()
            return rest.ifEmpty { name }
        }

    private val sizeInName: MatchResult?
        get() = Regex("\\b(\\d+)\\s?[kK]\\b").find(name)

    /** The balance that fails the account. */
    val limit: Int?
        get() = if (rule == LimitRule.Unknown) null else minOf(mark - maxLoss, lock ?: Int.MAX_VALUE)

    val isLocked
        get() = lock != null && rule.follows && mark - maxLoss >= lock

    /** Dollars left before the account fails. Null means the app cannot say. */
    fun room(today: TradingDay): Int? =
        limit?.let { maxOf(0, balance - it) } ?: if (day == today) told?.let { maxOf(0, it) } else null

    val failed
        get() = reached == true || atLimit

    private val atLimit
        get() = limit?.let { balance <= it } ?: told?.let { it <= 0 } ?: false

    /** How much of the allowed loss is gone, from 0 to 1. Unknown counts as all of it, so it never looks safe. */
    fun used(today: TradingDay): Double {
        val room = room(today)
        return if (room == null || maxLoss <= 0) 1.0 else (1 - room.toDouble() / maxLoss).coerceIn(0.0, 1.0)
    }

    /** Null when nobody has said where the account started. */
    val toTarget: Int?
        get() = if (start == 0 && mark > maxLoss) null else target?.let { maxOf(0, start + it - balance) }

    // What happens to it

    /** A new trading day began. Yesterday's last balance was its close, so the limit may have risen. */
    fun roll(today: TradingDay) =
        if (day >= today) this
        else
            copy(
                mark = if (rule == LimitRule.HighestClose) maxOf(mark, balance) else mark,
                day = today,
                told = null,
                unlogged = null,
                reached = if (rule == LimitRule.Unknown) null else reached,
            )

    fun traded(result: Int): PropAccount {
        val balance = balance + result
        val next =
            copy(
                balance = balance,
                told = told?.plus(result),
                mark = if (rule == LimitRule.HighestBalance) maxOf(mark, balance) else mark,
            )
        return if (next.atLimit) next.copy(reached = true) else next
    }

    /**
     * A trade given to this account after the fact. Yesterday's win was in yesterday's close, so the limit rose too.
     */
    fun traded(result: Int, tradingDay: TradingDay): PropAccount {
        val next = traded(result)
        val wasInAnEarlierClose = tradingDay < day && rule == LimitRule.HighestClose
        return if (wasInAnEarlierClose) next.copy(mark = maxOf(next.mark, next.balance)) else next
    }

    /**
     * A trade that was logged by mistake. [dip] is how far below today's balance the other trades went, as zero or
     * less.
     */
    fun undo(result: Int, dip: Int): PropAccount {
        val next = copy(reached = null).traded(-result)
        val low = next.limit?.let { next.balance + dip <= it } ?: next.told?.let { it + dip <= 0 } ?: false
        return if (low) next.copy(reached = true) else next
    }

    /**
     * The trader typed what the firm shows, in the middle of a session or after the close. [counts] when the morning's
     * balance was already known, so a drop has to be from today.
     */
    fun typeBalance(new: Int, closed: Boolean, counts: Boolean = false, now: Instant = Clock.now) =
        copy(
            unlogged = if (counts && rule != LimitRule.Unknown) minOf(0, (unlogged ?: 0) + new - balance) else unlogged,
            balance = new,
            reached = null,
            typedAt = now,
            day = TradingDay.at(now),
            mark =
                if (rule == LimitRule.HighestBalance || closed && rule == LimitRule.HighestClose) maxOf(mark, new)
                else mark,
        )

    fun typeHighest(new: Int) = if (rule.follows) copy(mark = maxOf(start, new)) else this

    /** The trader typed the dollars left, which says the balance was off. */
    fun typeRoom(new: Int, now: Instant = Clock.now) =
        copy(
            reached = null,
            typedAt = now,
            day = TradingDay.at(now),
            balance = limit?.plus(new) ?: balance,
            told = if (limit == null) new else told,
        )

    /** The firm's page shows a different failing balance, and the firm is right. */
    fun typeLimit(new: Int) =
        copy(reached = null, mark = new + maxLoss, lock = if (lock != null && new > lock) new else lock)

    fun paidOut(amount: Int) =
        copy(balance = balance - amount).let { if (lineAfterPayout != null) it.typeLimit(lineAfterPayout) else it }

    fun withRule(new: LimitRule, maxLoss: Int, lock: Int?, highest: Int?) =
        copy(
            reached = null,
            rule = new,
            maxLoss = maxLoss,
            lock = if (new.follows) lock else null,
            // Without a known start, the line stays where it is.
            mark = if (new.follows) maxOf(start, highest ?: start) else if (start == 0 && mark > 0) mark else start,
            told = if (new != LimitRule.Unknown) null else told,
        )

    companion object {
        fun new(
            name: String,
            start: Int,
            maxLoss: Int,
            rule: LimitRule,
            lock: Int? = null,
            target: Int? = null,
            dailyLoss: Int? = null,
            lineAfterPayout: Int? = null,
            rulesChecked: String? = null,
            balance: Int? = null,
            highest: Int? = null,
            now: Instant = Clock.now,
        ): PropAccount {
            val at = balance ?: start
            val mark = if (rule.follows) maxOf(start, highest ?: start) else start
            return PropAccount(
                name = name,
                start = start,
                maxLoss = maxLoss,
                rule = rule,
                lock = lock,
                target = target,
                dailyLoss = dailyLoss,
                lineAfterPayout = lineAfterPayout,
                rulesChecked = rulesChecked,
                balance = at,
                mark = if (rule == LimitRule.HighestBalance) maxOf(mark, at) else mark,
                day = TradingDay.at(now),
                typedAt = now,
            )
        }

        /** An account known only by the room the trader typed in the check-in. */
        fun told(name: String, told: Int, now: Instant = Clock.now) =
            new(name, 0, 0, LimitRule.Unknown, now = now).copy(told = told)
    }
}

/** Accounts whose rules were read on the firms' own help pages on January 1, 2027. */
@Serializable
data class Plan(
    val firm: String,
    val name: String,
    val start: Int,
    val maxLoss: Int,
    val rule: LimitRule,
    val lock: Int? = null,
    val target: Int? = null,
    val dailyLoss: Int? = null,
    val lineAfterPayout: Int? = null,
    /** Said out loud when the firm's rule has a catch the sums leave out. */
    val note: String? = null,
) {
    fun account(balance: Int, highest: Int?) =
        PropAccount.new(
            "$firm $name",
            start,
            maxLoss,
            rule,
            lock,
            target,
            dailyLoss,
            lineAfterPayout,
            checked,
            balance,
            highest,
        )

    companion object {
        const val checked = "January 1, 2027"
        val firms = listOf("Topstep", "Apex")
        private const val tradovate =
            "On Rithmic and WealthCharts the limit stops rising at the target. On Tradovate it never stops, so I keep it rising."

        val all: List<Plan> = buildList {
            val topstep = listOf(50 to 2_000, 100 to 3_000, 150 to 4_500)
            for ((size, loss) in topstep) add(
                Plan(
                    "Topstep",
                    "${size}K Combine",
                    size * 1000,
                    loss,
                    LimitRule.HighestClose,
                    lock = size * 1000,
                    target = size * 60,
                )
            )
            for ((size, loss) in topstep) add(
                Plan(
                    "Topstep",
                    "${size}K Express Funded",
                    0,
                    loss,
                    LimitRule.HighestClose,
                    lock = 0,
                    lineAfterPayout = 0,
                )
            )
            for ((size, loss, target, daily) in
                listOf(
                    listOf(25, 1_000, 1_500, 500),
                    listOf(50, 2_000, 3_000, 1_000),
                    listOf(100, 3_000, 6_000, 1_500),
                    listOf(150, 4_000, 9_000, 2_000),
                )) add(
                Plan(
                    "Apex",
                    "${size}K end of day",
                    size * 1000,
                    loss,
                    LimitRule.HighestClose,
                    target = target,
                    dailyLoss = daily,
                    note = tradovate,
                )
            )
            for ((size, loss, target) in
                listOf(
                    Triple(25, 1_000, 1_500),
                    Triple(50, 2_000, 3_000),
                    Triple(100, 3_000, 6_000),
                    Triple(150, 4_000, 9_000),
                )) add(
                Plan(
                    "Apex",
                    "${size}K intraday",
                    size * 1000,
                    loss,
                    LimitRule.HighestBalance,
                    target = target,
                    note = tradovate,
                )
            )
        }
    }
}

package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.journal.SavedFile
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Time
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.signedDollars
import java.io.File
import java.time.DateTimeException
import java.time.Instant
import java.time.OffsetDateTime
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer

/**
 * What the trader already has on the website, brought down to read: trades and pinned rules. Website trades never count
 * against the day's stop, because most of them are saved there as practice.
 */
class Website(file: File?) {
    @Serializable
    data class Entry(
        val id: String,
        val symbol: String,
        val direction: String,
        val pnl: Double?,
        val reflection: String,
        @Serializable(Time::class) val at: Instant,
    ) {
        val day
            get() = TradingDay.at(at)

        /** Null when the trader didn't write down a result. */
        val result: Int?
            get() = pnl?.whole

        /** Money first, the same as in the log. */
        val amount
            get() = result?.signedDollars ?: "No result"

        val what: String
            get() {
                val side =
                    when (direction.lowercase()) {
                        "short" -> "Short"
                        "long" -> "Long"
                        else -> ""
                    }
                return listOf(side, symbol.trim()).filter { it.isNotEmpty() }.joinToString(" ").ifEmpty { "A trade" } +
                    "."
            }
    }

    @Serializable data class Rule(val id: String, val body: String)

    @Serializable
    private data class Saved(
        val trades: List<Entry> = emptyList(),
        val rules: List<Rule> = emptyList(),
        /** Vault accounts that were already offered to the phone, so one removed here doesn't come back. */
        val seen: Set<String> = emptySet(),
    )

    private val kept = SavedFile(file, Saved.serializer()) { Saved() }
    private var fetched = 0L
    internal var changed: () -> Unit = {}

    val rules
        get() = kept.value.rules

    /** Trades written on the website. The ones sent from a phone are in the log already. */
    fun trades(besides: List<Trade>): List<Entry> {
        if (kept.value.trades.isEmpty()) return emptyList()
        val here = besides.mapTo(HashSet()) { it.id.lowercase() }
        return kept.value.trades.filter { it.id !in here }
    }

    internal fun forget() {
        kept.erase()
        fetched = 0
        changed()
    }

    @Suppress("PropertyName")
    @Serializable
    private class TradeRow(
        val id: String,
        val symbol: String,
        val direction: String,
        val pnl: Double?,
        val reflection: String,
        val created_at: String,
    )

    @Suppress("PropertyName")
    @Serializable
    private class VaultRow(
        val id: String,
        val firm_name: String,
        val account_type: String,
        val account_size: Double,
        val profit_target: Double,
        val max_drawdown: Double,
        val daily_drawdown: Double,
        val current_balance: Double,
    )

    /**
     * Brings everything down again, at most once every five minutes unless [now]. [known] are accounts the journal has
     * heard of, including ones that were removed.
     */
    internal suspend fun fetch(
        user: String,
        ledger: Ledger,
        known: Set<String>,
        now: Boolean,
        ask: suspend (String) -> String,
    ) {
        if (!now && System.currentTimeMillis() - fetched < 300_000) return
        val mine = "user_id=eq.${user.lowercase()}"
        val trades =
            all(
                "entries?select=id,symbol,direction,pnl,reflection,created_at&$mine&trade_context=neq.backtest&order=created_at.desc,id",
                TradeRow.serializer(),
                ask,
            )
        val rules =
            all(
                "pinned_rules?select=id,body&$mine&is_pinned=is.true&order=context,sort_order,created_at,id",
                Rule.serializer(),
                ask,
            )
        val vault =
            all(
                "prop_accounts?select=id,firm_name,account_type,account_size,profit_target,max_drawdown,daily_drawdown,current_balance&$mine&status=in.(active,payout_pending)&order=created_at,id",
                VaultRow.serializer(),
                ask,
            )

        val seen = kept.value.seen
        for (row in vault) {
            if (row.id in seen || row.id in known || ledger.book.accounts.any { it.id.equals(row.id, true) }) continue
            val account = account(row)
            // The same name is almost surely the same account, set up on the phone already.
            if (account.name.isEmpty() || ledger.book.accounts.any { it.name.equals(account.name, true) }) continue
            ledger.add(account)
        }
        if (ledger.saveFailed) throw Server.Failure.NotSaved()
        fetched = System.currentTimeMillis()
        val entries = trades.mapNotNull { row ->
            date(row.created_at)?.let { Entry(row.id, row.symbol, row.direction, row.pnl, row.reflection, it) }
        }
        kept.set(Saved(entries, rules, seen + vault.map { it.id }))
        changed()
    }

    /**
     * The Vault doesn't know how a limit moves, so the phone asks before it says how much room is left. It fills in
     * 10%, 10% and 5% by itself, so those numbers say nothing about the firm.
     */
    private fun account(row: VaultRow): PropAccount {
        fun chosen(value: Double, guess: Double) =
            if (value <= 0 || abs(value - row.account_size * guess) < 1 || value > MOST) null else value.roundToInt()
        return PropAccount.new(
                listOf(row.firm_name, row.account_type)
                    .map { it.trim() }
                    .filter { it.isNotEmpty() }
                    .joinToString(" ")
                    .take(30),
                row.account_size.whole,
                chosen(row.max_drawdown, 0.1) ?: 0,
                LimitRule.Unknown,
                target = chosen(row.profit_target, 0.1),
                dailyLoss = chosen(row.daily_drawdown, 0.05),
                balance = row.current_balance.whole,
            )
            .copy(id = row.id.uppercase())
    }

    /** Supabase gives at most 1,000 rows at a time. */
    private suspend fun <T> all(query: String, serializer: KSerializer<T>, ask: suspend (String) -> String): List<T> {
        val rows = mutableListOf<T>()
        while (true) {
            val text = ask("rest/v1/$query&limit=1000&offset=${rows.size}")
            val page =
                try {
                    json.decodeFromString(ListSerializer(serializer), text)
                } catch (_: IllegalArgumentException) {
                    throw Server.Failure.Unreadable()
                }
            rows += page
            if (page.size < 1000) return rows
        }
    }

    private companion object {
        const val MOST = 9_999_999.0
        val Double.whole
            get() = coerceIn(-MOST, MOST).roundToInt()

        fun date(text: String): Instant? =
            try {
                OffsetDateTime.parse(text).toInstant()
            } catch (_: DateTimeException) {
                null
            }
    }
}

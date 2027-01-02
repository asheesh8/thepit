package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** A setup the trader wrote down, in their own words. The website asks for the same things. */
@Serializable
data class Strategy(
    val id: String = newId(),
    val name: String = "",
    val words: Map<StrategyLine, String> = emptyMap(),
    /** Any trader on ThePit can read it and copy it. */
    val shared: Boolean = false,
    /** The strategy this one was copied from. */
    val copiedFrom: String? = null,
    @Serializable(Time::class) val at: Instant = Clock.now,
) {
    val written: List<StrategyLine>
        get() = StrategyLine.entries.filter { it in words }

    /** An empty [text] takes the line out. */
    fun write(line: StrategyLine, text: String): Strategy {
        val typed = text.trim()
        return copy(words = if (typed.isEmpty()) words - line else words + (line to typed))
    }

    /**
     * The market this strategy is for, when it is for one. A micro and its full size count as the same. What the trader
     * wrote decides. If they wrote nothing, it is the one market they have traded or tested it on.
     */
    fun findOnlyMarket(tradedOn: List<String>): String? {
        val typed = words[StrategyLine.Market] ?: return findSharedMarket(tradedOn)
        val names = typed.split(Regex("[^\\p{L}\\p{N}]+")).filter { Instrument.of(it) != null }
        return findSharedMarket(names)
    }

    /** The first of these if they all follow the same thing, such as MNQ and NQ. */
    private fun findSharedMarket(markets: List<String>): String? {
        val first = markets.firstOrNull() ?: return null
        val instrument = Instrument.of(first)
        val areAllTheSame = markets.all { if (instrument == null) it == first else Instrument.of(it) == instrument }
        return first.takeIf { areAllTheSame }
    }
}

/** One line of a strategy. [column] is its name in ThePit's strategies table. */
@Serializable
enum class StrategyLine(val column: String) {
    @SerialName("setup_conditions") Setup("setup_conditions"),
    @SerialName("entry_rules") Entry("entry_rules"),
    @SerialName("stop_rules") Stop("stop_rules"),
    @SerialName("take_profit_rules") Target("take_profit_rules"),
    @SerialName("risk_rules") Risk("risk_rules"),
    @SerialName("mistakes_to_avoid") Mistakes("mistakes_to_avoid"),
    @SerialName("invalidation_rules") Avoid("invalidation_rules"),
    @SerialName("market") Market("market"),
    @SerialName("timeframes") Timeframes("timeframes"),
    @SerialName("example_notes") Notes("example_notes"),
    @SerialName("mantra") Mantra("mantra");

    companion object {
        /** Asked when a strategy is written. The rest can be added later. */
        val asked = listOf(Setup, Entry, Stop, Target, Risk, Mistakes)

        /** Needed in the moment, so they stand on the strategy's own page. The others are one tap away. */
        val inTheMoment = listOf(Setup, Entry, Stop, Target)
    }
}

/** One trade on old charts. It never touches an account or a day's stop. */
@Serializable
data class TestTrade(
    val id: String = newId(),
    /** Null only for one made on the website and never linked. */
    val strategy: String? = null,
    @Serializable(Time::class) val at: Instant = Clock.now,
    val side: Side = Side.Long,
    val market: String = "",
    /** Dollars, as the website keeps it. */
    val result: Double? = null,
    /** The dollars in 1R. Tests from the website may not have it. */
    val risk: Double? = null,
    val note: String = "",
    val shared: Boolean = false,
) {
    /** The result counted in what was risked. */
    val multiple: Double?
        get() = if (result != null && risk != null && risk > 0) result / risk else null

    /** "+2R", "−1R", "0R", or dollars when nobody said what was risked. */
    val short: String
        get() = multiple?.signedR ?: result?.roundToInt()?.signedDollars ?: "no result"
}

/** What a run of tests showed, and the one thing to carry into the next run. */
@Serializable
data class WriteUp(
    val id: String = newId(),
    val strategy: String,
    val title: String = "",
    val body: String = "",
    val tests: Int? = null,
    val lesson: String = "",
    val next: String = "",
    val done: Boolean = false,
    val shared: Boolean = false,
    @Serializable(Time::class) val at: Instant = Clock.now,
)

/** What a strategy's trades or tests add up to. */
data class Score(
    val all: Int,
    val won: Int,
    val lost: Int,
    val dollars: Double,
    /** Null when some of them don't say what was risked. */
    val multiple: Double? = null,
) {
    private val isEven
        get() = if (multiple != null) abs(multiple).inR == "0R" else abs(dollars).roundToInt() == 0

    /** "+6.5R", "−$120", "0R" */
    val sum: String
        get() = multiple?.signedR ?: dollars.roundToInt().signedDollars

    /** "up 6.5R", "down $120", "even" */
    val net: String
        get() = if (isEven) "even" else sum.replace("+", "up ").replace("−", "down ")

    companion object {
        /** With fewer than this, a good or bad run says little. */
        const val ENOUGH = 20

        fun ofTests(tests: List<TestTrade>): Score {
            val multiples = tests.mapNotNull { it.multiple }
            return Score(
                all = tests.size,
                won = tests.count { (it.result ?: 0.0) > 0 },
                lost = tests.count { (it.result ?: 0.0) < 0 },
                dollars = tests.sumOf { it.result ?: 0.0 },
                multiple = if (tests.isNotEmpty() && multiples.size == tests.size) multiples.sum() else null,
            )
        }

        fun ofTrades(trades: List<Trade>) =
            Score(
                all = trades.size,
                won = trades.count { it.result > 0 },
                lost = trades.count { it.lost },
                dollars = trades.net.toDouble(),
            )
    }
}

/** "2R", "1.5R" */
val Double.inR: String
    get() {
        val tenths = (this * 10).roundToInt()
        return (if (tenths % 10 == 0) "${tenths / 10}" else "${tenths / 10.0}") + "R"
    }

/** "+2R", "−1.5R", "0R" */
val Double.signedR: String
    get() {
        val size = abs(this).inR
        if (size == "0R") return size
        return (if (this > 0) "+" else "−") + size
    }

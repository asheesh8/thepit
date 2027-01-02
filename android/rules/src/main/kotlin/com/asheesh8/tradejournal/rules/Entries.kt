package com.asheesh8.tradejournal.rules

import java.time.Instant
import java.util.UUID
import kotlin.math.abs
import kotlinx.serialization.Serializable

fun newId() = UUID.randomUUID().toString().uppercase()

@Serializable
enum class Side {
    short,
    long,
}

@Serializable
enum class Tag(val label: String) {
    chased("chased it"),
    gettingBack("was getting it back"),
    tooBig("went too big"),
    movedStop("moved my stop"),
    bored("was bored"),
    missingIt("was scared of missing it");

    /** Short enough for a list: "No, chased it". */
    val reason
        get() =
            when (this) {
                gettingBack -> "getting it back"
                tooBig -> "too big"
                movedStop -> "moved stop"
                missingIt -> "fear of missing it"
                else -> label
            }
}

@Serializable
enum class Want(val label: String) {
    nextSetup("my next setup"),
    moneyBack("my money back"),
}

/** How a planned trade was handled once it was on. */
@Serializable
enum class Handled(val label: String) {
    leftAlone("left it alone"),
    tookEarly("took profit early"),
    movedStop("moved my stop"),
    closedScared("closed it scared"),
}

@Serializable
data class Trade(
    val id: String = newId(),
    @Serializable(Time::class) val at: Instant = Clock.now,
    val day: TradingDay = TradingDay.at(),
    val result: Int = 0,
    val side: Side = Side.long,
    val market: String = "",
    val account: String? = null,
    val inPlan: Boolean = true,
    val tag: Tag? = null,
    val handled: Handled? = null,
    val want: Want? = null,
    val note: String = "",
    /** A chart picture is kept next to the ledger, named after the trade. */
    val hasChart: Boolean? = null,
    /** The strategy it was a trade of. */
    val strategy: String? = null,
    /** Prices and risk, added afterwards. */
    val details: TradeDetails? = null,
) {
    val lost
        get() = result < 0

    val short: List<Phrase>
        get() = buildList {
            add(app("${if (side == Side.long) "Long" else "Short"} $market."))
            add(plan(inPlan, starts = true))
            tag?.let { add(app("I ${it.label}.")) }
            handled?.let { if (it != Handled.leftAlone) add(app("I ${it.label}.")) }
        }

    val sentence: List<Phrase>
        get() = buildList {
            if (result == 0) addAll(listOf(app("I"), mine("broke even")))
            else addAll(listOf(app(if (lost) "I lost" else "I made"), mine(abs(result).dollars)))
            addAll(listOf(mine("${side.name} $market."), app("It was"), plan(inPlan)))
            tag?.let {
                add(app("I"))
                add(mine("${it.label}."))
            }
            handled?.let {
                add(app("Once in, I"))
                add(mine("${it.label}."))
            }
            want?.let {
                add(app("I wanted"))
                add(mine("${it.label}."))
            }
        }

    companion object {
        val markets = listOf("MNQ", "NQ", "MES", "ES", "MGC")
    }
}

val List<Trade>.net
    get() = sumOf { it.result }
/** The most these trades were down, in order, as zero or less. */
val List<Trade>.low: Int
    get() {
        var net = 0
        var low = 0
        for (trade in this) {
            net += trade.result
            low = minOf(low, net)
        }
        return low
    }
/** "1 trade wasn't in my plan." */
val List<Trade>.outsidePlan: List<Phrase>
    get() = count {
        !it.inPlan
    }
        .let {
            if (it == 0) emptyList()
            else listOf(mine(it.of("trade")), app(if (it == 1) "wasn’t in my plan." else "weren’t in my plan."))
        }

@Serializable
enum class Limits(val label: String) {
    kept("kept my limits"),
    pastLoss("went past my loss"),
    tooMany("took too many trades"),
    sizedUp("sized up"),
    movedStop("moved my stop"),
}

@Serializable
enum class Hit(val label: String) {
    no("not at all"),
    little("a little"),
    hard("hard"),
    veryHard("very hard"),
}

/** How last session's note to yourself went. */
@Serializable
enum class Goal(val label: String) {
    did("did it"),
    mostly("mostly did it"),
    didNot("didn’t do it"),
}

/** What the setup did on a day with no trade. */
@Serializable
enum class Waited(val label: String) {
    came("came, and I sat out"),
    never("never came"),
    without("went without me"),
}

/** The questions at the end of the day. */
@Serializable
data class Closing(
    val day: TradingDay,
    val traded: Boolean,
    val goalNote: String? = null,
    val goal: Goal? = null,
    val waited: Waited? = null,
    val kept: Limits? = null,
    val hit: Hit? = null,
    val note: String = "",
    @Serializable(Time::class) val signedAt: Instant? = null,
    /** The stop signed that morning, and how many trades there were at the close. */
    val stop: Stop? = null,
    val count: Int? = null,
    /** What the log says was broken, whatever the answer was. */
    val logged: Limits? = null,
) {
    val outcome: Limits?
        get() = if (kept == Limits.kept) logged ?: Limits.kept else kept

    /** A day with no trade is a day the limits were kept. */
    val keptLimits
        get() = !traded || outcome == Limits.kept

    /** Follows "I traded twice and". */
    val result: List<Phrase>
        get() {
            val kept = kept ?: return emptyList()
            val outcome = outcome ?: return emptyList()
            return if (kept == outcome) listOf(mine("${kept.label}."))
            else listOf(app("said I"), mine("${kept.label},"), app("but"), mine("${outcome.label}."))
        }

    companion object {
        /**
         * Going a little past the stop on the last trade is slippage. Trading again after it, or far past it, is not.
         */
        fun broken(trades: List<Trade>, stop: Stop?): Limits? {
            if (stop == null || trades.isEmpty()) return null
            if (stop.trades == 0) return Limits.tooMany
            var net = 0
            trades.forEachIndexed { i, trade ->
                net += trade.result
                if (-net * 10 > stop.loss * 11) return Limits.pastLoss
                if (net <= -stop.loss && i != trades.lastIndex) return Limits.pastLoss
            }
            return if (trades.size > stop.trades) Limits.tooMany else null
        }
    }
}

@Serializable
enum class MoneyKind {
    fee,
    payout,
}

@Serializable
data class Money(
    val id: String = newId(),
    val kind: MoneyKind,
    val amount: Int,
    val account: String = "",
    val day: TradingDay = TradingDay.at(),
)

@Serializable
data class WeekNote(
    /** The week's Monday. */
    val week: TradingDay,
    val broke: Limits? = null,
    val change: String,
)

@Serializable
enum class HoldReason {
    twoLosses,
    moneyBack,
}

/** The trader's own promise, being kept. */
@Serializable
data class Hold(
    val day: TradingDay,
    val promise: Promise,
    val reason: HoldReason,
    /** They signed this promise today. Without a check-in the app offers the walk. */
    val signed: Boolean,
    @Serializable(Time::class) val until: Instant,
)

package com.asheesh8.tradejournal.rules

import kotlinx.serialization.Serializable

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

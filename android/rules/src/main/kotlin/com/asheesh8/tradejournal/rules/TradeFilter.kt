package com.asheesh8.tradejournal.rules

import kotlinx.serialization.Serializable

/** Which trades to show. Anything left empty shows all of them. The app always opens on every trade. */
@Serializable
data class TradeFilter(
    val inPlan: Boolean? = null,
    val session: Session? = null,
    val account: String? = null,
) {
    val isOn
        get() = this != TradeFilter()

    fun shows(trade: Trade): Boolean {
        if (inPlan != null && trade.inPlan != inPlan) return false
        if (session != null && trade.session != session) return false
        return account == null || trade.account == account
    }
}

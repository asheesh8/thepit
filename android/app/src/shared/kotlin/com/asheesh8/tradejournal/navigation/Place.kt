package com.asheesh8.tradejournal.navigation

import com.asheesh8.tradejournal.rules.TradeFilter
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import kotlinx.serialization.Serializable

/**
 * Where the trader was when Android closed the app. An older version may have written it, so these names stay, and
 * whatever is added needs a value of its own.
 */
@Serializable
data class Place(
    val tab: Tab,
    val page: Page,
    val day: TradingDay,
    val earlier: TradingDay?,
    val part: JournalPart = JournalPart.Trades,
    val under: List<Page> = emptyList(),
    val tradeFilter: TradeFilter = TradeFilter(),
) {
    fun write() = json.encodeToString(serializer(), this)

    companion object {
        /** Null when it can't be read, and then the app opens on Today. */
        fun read(text: String): Place? =
            try {
                json.decodeFromString(serializer(), renameMoved(text))
            } catch (_: IllegalArgumentException) {
                null
            }

        /** A page is written with the folder of its class, and both of these have moved since the first version. */
        private fun renameMoved(text: String) =
            text
                .replace("tradejournal.Page.", "tradejournal.navigation.Page.")
                .replace("tradejournal.rules.BossSubject.", "tradejournal.data.pitboss.BossSubject.")
    }
}

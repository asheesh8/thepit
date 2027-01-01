package com.asheesh8.tradejournal.rules

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class TradeDetailsTest {
    @Test
    fun readsAPriceHoweverItIsTyped() {
        assertEquals(21_450.25, readPrice("21450.25"))
        assertEquals(21_450.25, readPrice("21,450.25"))
        assertEquals(21_450.0, readPrice("21,450"))
        assertEquals(21_450.25, readPrice("21450,25"))
        assertNull(readPrice(""))
        assertNull(readPrice("0"))
    }

    @Test
    fun saysPricesAndWhatItMadeForTheRisk() {
        val trade = Trade(result = -100, market = "MNQ")
        assertNull(trade.multiple)
        val details = TradeDetails(entry = 21_450.25, exit = 21_431.0, risk = 100)
        assertEquals("21,450.25 to 21,431", details.prices)
        assertEquals("−1R", trade.copy(details = details).multiple?.signedR)
        assertEquals("+1.5R", 1.5.signedR)
    }

    @Test
    fun emptyDetailsAreTakenOut() {
        val ledger = Ledger(null)
        val trade = Trade(result = -5)
        ledger.add(trade, null)
        ledger.writeDetails(trade.id, TradeDetails(risk = 100))
        assertEquals(100, ledger.book.trades[0].details?.risk)
        ledger.writeDetails(trade.id, TradeDetails())
        assertNull(ledger.book.trades[0].details)
    }
}

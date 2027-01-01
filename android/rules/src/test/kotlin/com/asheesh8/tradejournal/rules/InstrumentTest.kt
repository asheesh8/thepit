package com.asheesh8.tradejournal.rules

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class InstrumentTest {
    @Test
    fun microAndFullAreTheSameMarket() {
        assertEquals(Instrument.Nasdaq, Instrument.of("MNQ"))
        assertEquals(Instrument.Nasdaq, Instrument.of("NQ"))
        assertEquals("Micro Nasdaq", Instrument.nameOf("MNQ"))
        assertEquals("Nasdaq", Instrument.nameOf("NQ"))
        assertEquals("Micro gold", Instrument.nameOf("MGC"))
        assertEquals("Gold", Instrument.nameOf("GC"))
    }

    @Test
    fun aContractMonthDoesNotHideTheMarket() {
        assertEquals(Instrument.Nasdaq, Instrument.of("MNQH7"))
        assertEquals(Instrument.SAndP, Instrument.of(" /esz26 "))
        assertEquals(Instrument.Gold, Instrument.of("GC1!"))
        // The symbol itself ends like a contract month, and still has to be found.
        assertEquals(Instrument.Russell, Instrument.of("M2K"))
    }

    @Test
    fun otherMarketsStayUnknown() {
        assertNull(Instrument.of("TSLA"))
        assertNull(Instrument.of(""))
        assertNull(Instrument.nameOf("6E"))
    }
}

package com.asheesh8.tradejournal.rules

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AccountSizeTest {
    @Test
    fun theSizeLeavesTheNameWhenItStandsBesideIt() {
        assertEquals("Topstep Combine", account("Topstep 50K Combine", start = 50_000).nameWithoutSize)
        assertEquals("Lucid", account("Lucid 25K", start = 0).nameWithoutSize)
        assertEquals("Apex #2", account("Apex 50k #2", start = 50_000).nameWithoutSize)
    }

    @Test
    fun aNameStaysWholeWhenItSaysSomethingElse() {
        assertEquals("My eval", account("My eval", start = 50_000).nameWithoutSize)
        assertEquals("50K", account("50K", start = 50_000).nameWithoutSize)
        // The size beside it would say 50, so this number is the only place the 100 is seen.
        assertEquals("Apex 100K", account("Apex 100K", start = 50_000).nameWithoutSize)
    }

    @Test
    fun theSizeCanComeFromTheName() {
        assertEquals(50, account("Apex", start = 50_000).sizeInThousands)
        assertEquals(25, account("Lucid 25K", start = 0).sizeInThousands)
        assertNull(account("Lucid", start = 0).sizeInThousands)
    }

    private fun account(name: String, start: Int) =
        PropAccount(
            name = name,
            start = start,
            maxLoss = 2_000,
            rule = LimitRule.fixed,
            balance = start,
            mark = start,
            day = TradingDay.at(),
            typedAt = Clock.now,
        )
}

package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.balance
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** What was already on the website comes down to read. */
class WebsiteSyncTest : LocalServer() {
    @Test
    fun websiteTradesComeDownAndDoNotCount() = test {
        val trader = person()
        val phone = Phone()
        val id = trader.id
        trader.send(
            "rest/v1/entries",
            (0 until 1203).joinToString(",", "[", "]") {
                """{"user_id":"$id","symbol":"NQ","pnl":-250.5,"reflection":"r$it","created_at":"2026-12-${10 + it % 20}T15:00:00.123Z"}"""
            },
        )
        trader.send(
            "rest/v1/entries",
            """[{"user_id":"$id","symbol":"ES","trade_context":"backtest"},{"user_id":"$id","symbol":"ES","trade_context":"personal_sim"}]""",
        )
        fill(phone)
        phone.signIn(trader)
        fun web() = phone.sync.website.trades(phone.trades)
        assertFine(phone)
        assertEquals(1204, web().size)
        assertEquals(1, web().count { it.result == null })
        assertEquals(1, phone.trades.size)
        val before = phone.calls
        phone.settle()
        assertEquals(before + 1, phone.calls)
        phone.reopen()
        assertEquals(1204, web().size)
        // A trade taken off the phone but shared on the website is the website's now.
        val mine = phone.trades[0]
        trader.send("rest/v1/entries?id=eq.${mine.id}", """{"is_public":true}""", "PATCH")
        phone.ledger.remove(mine)
        phone.sync.now(everything = true)
        assertTrue(web().any { it.id.equals(mine.id, true) })
        assertTrue(phone.sync.erase() && phone.sync.website.trades(emptyList()).isEmpty())
    }

    @Test
    fun vaultAccountsAndRulesComeDown() = test {
        val trader = person()
        val one = Phone()
        val two = Phone()
        val id = trader.id
        fun vault(
            firm: String,
            type: String,
            target: Int,
            max: Int,
            daily: Int,
            balance: Int,
            status: String = "active",
        ) =
            """{"user_id":"$id","firm_name":"$firm","account_type":"$type","account_size":50000,"profit_target":$target,"max_drawdown":$max,"daily_drawdown":$daily,"current_balance":$balance,"status":"$status"}"""
        trader.send(
            "rest/v1/prop_accounts",
            "[${vault("Apex", "50K", 3_000, 5_000, 1_000, 50_700)},${vault("topstep 50K", "Combine", 3_000, 2_000, 2_500, 1)},${vault("Old", "", 1, 1, 1, 1, "failed")}]",
        )
        fun rule(body: String, context: String, pinned: Boolean) =
            """{"user_id":"$id","body":"$body","context":"$context","is_pinned":$pinned}"""
        trader.send(
            "rest/v1/pinned_rules",
            "[${rule("Second", "log_trade", true)},${rule("First", "global", true)},${rule("No", "global", false)}]",
        )
        fill(one)
        one.signIn(trader)
        assertFine(one)
        assertEquals(listOf("First", "Second"), one.sync.website.rules.map { it.body })
        assertEquals(listOf("Topstep 50K Combine", "Apex 50K"), one.ledger.book.accounts.map { it.name })
        // 10% was the website's own guess, so the phone asks instead of trusting it.
        val apex = one.ledger.book.accounts[1]
        assertTrue(
            apex.rule == LimitRule.Unknown &&
                apex.room(day) == null &&
                apex.maxLoss == 0 &&
                apex.target == 3_000 &&
                apex.dailyLoss == 1_000 &&
                apex.balance == 50_700
        )
        // Told its rules on one phone, and the other phone hears about that instead of the Vault's version.
        one.ledger.update(apex.id) { it.withRule(LimitRule.HighestBalance, 2_000, null, 51_000) }
        one.settle()
        two.signIn(trader)
        assertEquals(LimitRule.HighestBalance, two.ledger.account(apex.id)?.rule)
        assertSame(one, two)
        // Removed on the phone, it stays removed, also on a phone that is new.
        one.ledger.change { it.copy(accounts = it.accounts.filter { account -> account.id != apex.id }) }
        one.sync.now(everything = true)
        one.reopen()
        one.sync.now(everything = true)
        val three = Phone()
        three.signIn(trader)
        assertTrue(one.ledger.account(apex.id) == null && three.ledger.account(apex.id) == null)
    }
}

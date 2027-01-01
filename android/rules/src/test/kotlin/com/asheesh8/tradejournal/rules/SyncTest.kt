package com.asheesh8.tradejournal.rules

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assume
import org.junit.Before
import java.io.File
import java.io.IOException
import java.net.URI
import java.net.URLEncoder
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.time.Instant
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Real sign-ins and a real database, on this machine only. Started by android/ci/server.sh, and left out without it. Every test makes its own traders. */
class SyncTest {
    private val main = Executors.newSingleThreadExecutor().asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + main)
    private val day = TradingDay.at()
    private fun test(run: suspend () -> Unit) = runBlocking(main) { run() }

    @Before fun onlyWithTheLocalServer() = Assume.assumeTrue(System.getenv("LOCAL_SERVER") == "yes")

    private inner class Phone(private val port: Int = 54321) {
        val folder: File = Files.createTempDirectory("phone").toFile()
        var down = false
        var kept: Server.Session? = null
        var calls = 0
        var before: (suspend () -> Unit)? = null
        lateinit var store: Store
        lateinit var ledger: Ledger
        lateinit var sync: Sync
        init { reopen() }

        /** The app was closed and opened again. */
        fun reopen() {
            val server = Server("http://localhost:$port", "local") { request ->
                if (down) throw IOException("No connection")
                calls++
                if ("sync_journal" in request.address) before?.let { before = null; it() }
                Server.overTheNetwork(request)
            }
            val secrets = object : Secrets { override fun read() = kept; override fun save(session: Server.Session?) = true.also { kept = session } }
            store = Store(File(folder, "check-ins.json")); ledger = Ledger(File(folder, "ledger.json"))
            sync = Sync(server, File(folder, "account.json"), secrets, store, ledger, scope)
        }
        val trades get() = ledger.book.trades
        suspend fun settle() = sync.now()
        suspend fun signIn(trader: Person) { assertNull(sync.signIn(trader.email, "correct horse")); finish() }
        /** The first copy starts by itself after signing in. */
        suspend fun finish() { delay(50); while (sync.busy) delay(20); sync.now() }
    }

    private class Person(val email: String, val id: String, val access: String) {
        fun rows(query: String, visitor: Boolean = false) = json.parseToJsonElement(call("rest/v1/$query", null, if (visitor) null else access, "GET")).let { it as? JsonArray }.orEmpty().map { it.jsonObject }
        fun send(path: String, body: String?, method: String = "POST") = call(path, body, access, method)
    }

    private fun person(username: String? = null): Person {
        val email = "${UUID.randomUUID()}@example.com"
        val made = json.parseToJsonElement(call("auth/v1/signup", """{"email":"$email","password":"correct horse","data":{${username?.let { "\"username\":\"$it\"" }.orEmpty()}}}""", null)).jsonObject
        return Person(email, made["user"]!!.jsonObject["id"]!!.jsonPrimitive.content, made["access_token"]!!.jsonPrimitive.content)
    }

    private fun account(name: String = "Topstep 50K Combine") = PropAccount.new(name, 50_000, 2_000, LimitRule.highestClose, lock = 50_000, balance = 50_200, highest = 51_500)
    private fun trade(result: Int, account: PropAccount? = null, at: Instant = Clock.now) =
        Trade(at = at, result = result, side = Side.short, market = "MNQ", account = account?.id, inPlan = false, tag = Tag.gettingBack, note = "too early")
    private fun checkIn(loss: Int = 300, at: Instant = Clock.now) = CheckIn(
        day, Sleep.sevenPlus, Mood.calm, Push.nothing, Argument.no, body = Body.high, keptGoingAfterBody = true, account = Account("Topstep 50K Combine", 700),
        stop = Stop(loss, 3), setup = Setup.openingRange, promise = Promise.walkAway, signedAt = at,
    )

    private fun fill(phone: Phone): PropAccount {
        val account = account()
        phone.ledger.change { it.copy(accounts = listOf(account)) }
        phone.ledger.add(trade(-100, account), Promise.walkAway)
        phone.ledger.add(Money(kind = MoneyKind.fee, amount = 95, account = account.name))
        phone.ledger.close(Closing(day.previous, traded = false, note = "wait", signedAt = Clock.now))
        phone.ledger.change { it.copy(weeks = listOf(WeekNote(day.week[0], change = "two trades"))) }
        phone.store.sign(checkIn())
        return account
    }

    private fun assertSame(a: Phone, b: Phone, checkIns: Boolean = false) =
        assertEquals(Journal(a.store.signed.takeIf { checkIns }, a.ledger.book).items, Journal(b.store.signed.takeIf { checkIns }, b.ledger.book).items)
    private fun assertFine(vararg phones: Phone) = phones.forEach { assertNull(it.sync.trouble) }

    @Test fun aNewPhoneGetsTheWholeJournalBack() = test {
        val trader = person(); val old = Phone(); val new = Phone()
        fill(old)
        old.signIn(trader); new.signIn(trader)
        assertFine(old, new); assertSame(old, new)
        assertEquals(1, new.trades.size)
        assertEquals(600, new.ledger.book.accounts[0].room(day))
        // Check-ins stay home until the trader says otherwise.
        assertTrue(new.store.signed.isEmpty() && trader.rows("journal_items?kind=eq.checkin").isEmpty())
        // Nothing left to say.
        val calls = old.calls
        old.settle()
        assertEquals(calls + 1, old.calls)
        new.reopen(); new.settle()
        assertSame(old, new)
    }

    @Test fun tradesShowOnTheWebsiteAndStayPrivate() = test {
        val trader = person(); val phone = Phone(); val account = fill(phone)
        phone.signIn(trader)
        val row = trader.rows("entries?select=*&user_id=eq.${trader.id}").single()
        fun says(name: String) = row[name]!!.jsonPrimitive.content
        assertEquals(listOf("MNQ", "short", "-100", "combine", "too early", "false"), listOf("symbol", "direction", "pnl", "trade_context", "reflection", "is_public").map(::says))
        assertEquals(listOf("unplanned", "revenge"), row["tags"]!!.jsonArray.map { it.jsonPrimitive.content })
        assertTrue(trader.rows("entries?select=id&id=eq.${says("id")}", visitor = true).isEmpty())
        // Removed on the phone, gone from the website.
        phone.ledger.remove(phone.trades[0]); phone.settle()
        assertTrue(trader.rows("entries?select=id&user_id=eq.${trader.id}").isEmpty())
        // Shared on the website, kept there.
        phone.ledger.add(trade(50, account), null); phone.settle()
        trader.send("rest/v1/entries?user_id=eq.${trader.id}", """{"is_public":true,"reflection":"mine"}""", "PATCH")
        phone.ledger.remove(phone.trades[0]); phone.settle()
        assertEquals("mine", trader.rows("entries?select=reflection&user_id=eq.${trader.id}", visitor = true)[0]["reflection"]!!.jsonPrimitive.content)
    }

    @Test fun workWithoutAConnectionIsSentLater() = test {
        val trader = person(); val phone = Phone(); val other = Phone(); val account = fill(phone)
        phone.signIn(trader)
        phone.down = true
        phone.ledger.add(trade(-50, account), Promise.walkAway); phone.settle()
        assertTrue(phone.sync.trouble == Sync.Trouble.Offline && phone.sync.isOn)
        phone.reopen(); phone.down = false; phone.settle()
        assertFine(phone)
        other.signIn(trader)
        assertTrue(other.ledger.trades(day).size == 2 && other.ledger.lossesInARow(day) == 2 && other.ledger.book.hold != null)
    }

    /** The answer never arrived, so the phone sends the same thing twice. */
    @Test fun aLostAnswerDoesNotDoubleATrade() = test {
        val trader = person(); val phone = Phone(); val account = fill(phone)
        phone.signIn(trader)
        val file = File(phone.folder, "account.json"); val before = file.readText()
        phone.ledger.add(trade(-50, account), null); phone.settle()
        // Put the phone back to what it knew before the answer.
        file.writeText(before)
        phone.reopen(); phone.settle()
        assertFine(phone)
        assertEquals(2, phone.trades.size)
        assertEquals(2, trader.rows("entries?select=id&user_id=eq.${trader.id}").size)
    }

    @Test fun twoPhonesAtOnceKeepBothTradesAndTheSmallerRoom() = test {
        val trader = person(); val one = Phone(); val two = Phone(); val account = fill(one)
        one.signIn(trader); two.signIn(trader)
        one.ledger.add(trade(-100, account, Clock.now.plusSeconds(2)), null)
        two.ledger.add(trade(200, account, Clock.now.plusSeconds(1)), null)
        one.settle(); two.settle(); one.settle()
        assertSame(one, two)
        assertEquals(listOf(-100, 200, -100), one.trades.map { it.result }); assertEquals(one.trades, two.trades)
        assertEquals(500, one.ledger.book.accounts[0].room(day))
    }

    /** The other phone gets in between this phone reading and writing. */
    @Test fun aChangeThatLandsInBetweenIsNotOverwritten() = test {
        val trader = person(); val one = Phone(); val two = Phone(); val account = fill(one)
        one.signIn(trader); two.signIn(trader)
        one.ledger.update(account.id) { it.typeBalance(50_100, closed = false) }
        two.ledger.update(account.id) { it.typeBalance(49_900, closed = false) }
        one.before = { two.settle() }
        one.settle(); two.settle()
        assertEquals(49_900, one.ledger.book.accounts[0].balance); assertSame(one, two)
    }

    /** Something is written while the phone is waiting for an answer. */
    @Test fun writingDuringASyncIsKept() = test {
        val trader = person(); val one = Phone(); val two = Phone(); val account = fill(one)
        one.signIn(trader)
        one.ledger.add(trade(-10, account), null)
        one.before = { one.ledger.add(trade(-20, account), null) }
        one.settle(); two.signIn(trader)
        assertEquals(3, one.trades.size); assertSame(one, two)
    }

    @Test fun deletingAndEditing() = test {
        val trader = person(); val one = Phone(); val two = Phone()
        fill(one); one.signIn(trader); two.signIn(trader)
        one.ledger.remove(one.trades[0]); one.settle(); two.settle()
        assertTrue(two.trades.isEmpty()); assertSame(one, two)
        // A deleted week note that was rewritten on the other phone comes back.
        one.ledger.change { it.copy(weeks = emptyList()) }
        two.ledger.change { it.copy(weeks = it.weeks.map { week -> week.copy(change = "one trade") }) }
        one.settle(); two.settle(); one.settle()
        assertEquals("one trade", one.ledger.book.weeks.single().change); assertSame(one, two)
    }

    @Test fun theFirstSignedCheckInStands() = test {
        val trader = person(); val one = Phone(); val two = Phone()
        one.signIn(trader); two.signIn(trader)
        assertTrue(one.sync.send(checkIns = true) && two.sync.send(checkIns = true))
        one.finish(); two.finish()
        one.store.sign(checkIn(300, Clock.now.minusSeconds(600))); two.store.sign(checkIn(900))
        two.settle(); one.settle(); two.settle()
        assertEquals(listOf(300, 300), listOf(one, two).map { it.store.today(day).stop?.loss })
    }

    @Test fun turningCheckInsOffTakesThemOutOfTheAccountOnly() = test {
        val trader = person(); val one = Phone(); val two = Phone()
        fill(one); one.signIn(trader); assertTrue(one.sync.send(checkIns = true)); one.finish()
        two.signIn(trader); assertTrue(two.sync.send(checkIns = true)); two.finish()
        assertSame(one, two, checkIns = true); assertEquals(1, two.store.signed.size)
        assertTrue(one.sync.send(checkIns = false)); one.finish(); two.settle()
        assertTrue(one.store.signed.size == 1 && two.store.signed.size == 1 && trader.rows("journal_items?kind=eq.checkin").isEmpty())
        assertTrue(one.sync.send(checkIns = true)); one.finish()
        assertEquals(1, trader.rows("journal_items?kind=eq.checkin").size)
        one.down = true
        assertTrue(!one.sync.send(checkIns = false) && one.sync.known!!.checkIns)
    }

    @Test fun aBookThatCannotBeReadDeletesNothing() = test {
        val trader = person(); val phone = Phone()
        fill(phone); phone.signIn(trader)
        assertTrue(phone.sync.send(checkIns = true)); phone.finish()
        File(phone.folder, "ledger.json").writeText("not a book"); File(phone.folder, "check-ins.json").delete()
        phone.reopen()
        assertTrue(phone.trades.isEmpty() && phone.store.signed.isEmpty())
        phone.settle()
        assertTrue(phone.trades.size == 1 && phone.ledger.book.accounts.size == 1 && phone.store.signed.size == 1)
        assertEquals(1, trader.rows("entries?select=id&user_id=eq.${trader.id}").size)
    }

    @Test fun deletingEverythingEmptiesTheAccountAndTheOtherPhone() = test {
        val trader = person(); val one = Phone(); val two = Phone()
        fill(one); one.signIn(trader); two.signIn(trader)
        one.down = true
        assertTrue(!one.sync.erase() && one.sync.isOn)
        one.down = false
        one.ledger.add(Money(kind = MoneyKind.fee, amount = 1)); one.sync.soon(0)
        assertTrue(one.sync.erase()); one.ledger.erase(); one.store.erase()
        assertTrue(!one.sync.isOn && one.sync.known == null && one.kept == null)
        assertTrue(trader.rows("journal_items?body=not.is.null").isEmpty() && trader.rows("entries?select=id&user_id=eq.${trader.id}").isEmpty())
        two.settle()
        assertTrue(two.trades.isEmpty() && two.ledger.book.accounts.isEmpty())
        // Starting over in the same account works.
        fill(one); one.signIn(trader); two.settle()
        assertSame(one, two); assertEquals(1, two.trades.size)
    }

    @Test fun signingIn() = test {
        val trader = person(); val other = person(); val phone = Phone()
        assertEquals(Sync.Problem.Wrong, phone.sync.signIn(trader.email, "wrong"))
        phone.down = true
        assertEquals(Sync.Problem.Offline, phone.sync.signIn(trader.email, "correct horse"))
        phone.down = false
        fill(phone); phone.signIn(trader)
        phone.sync.signOut()
        assertTrue(!phone.sync.isOn && phone.kept == null && phone.trades.size == 1)
        // One trader's journal never goes into another's account.
        assertEquals(Sync.Problem.SomeoneElse(trader.email), phone.sync.signIn(other.email, "correct horse"))
        assertTrue(other.rows("journal_items?select=key").isEmpty())
        phone.ledger.add(trade(5), null)
        phone.signIn(trader)
        assertEquals(2, trader.rows("entries?select=id&user_id=eq.${trader.id}").size)
    }

    @Test fun anOldSignInIsRenewedAndAnEndedOneSaysSo() = test {
        val trader = person(); val phone = Phone()
        fill(phone); phone.signIn(trader)
        val first = phone.kept!!
        phone.kept = first.copy(until = 0); phone.reopen(); phone.settle()
        assertFine(phone); assertTrue(phone.kept!!.refresh != first.refresh)
        // The server says no to a sign-in that looked fine.
        phone.kept = phone.kept!!.copy(access = "not.a.token"); phone.reopen(); phone.settle()
        assertFine(phone); assertTrue(phone.kept!!.access != "not.a.token")
        phone.kept = phone.kept!!.copy(refresh = "gone", until = 0); phone.reopen(); phone.settle()
        assertTrue(phone.sync.trouble == Sync.Trouble.SignedOut && !phone.sync.isOn && phone.trades.size == 1)
        phone.signIn(trader)
        assertFine(phone)
    }

    @Test fun aFreshInstallStartsSignedOut() = test {
        val phone = Phone()
        phone.signIn(person())
        File(phone.folder, "account.json").delete()
        phone.reopen()
        assertTrue(!phone.sync.isOn && phone.kept == null)
    }

    /** The same account set up by hand on both phones before signing in. */
    @Test fun twoAccountsWithOneNameStayApart() = test {
        val trader = person(); val one = Phone(); val two = Phone()
        fill(one); fill(two)
        one.signIn(trader); two.signIn(trader); one.settle()
        assertEquals(setOf("Topstep 50K Combine", "Topstep 50K Combine #2"), one.ledger.book.accounts.map { it.name }.toSet()); assertSame(one, two)
        assertEquals("Topstep 50K Combine #2", two.store.signed[0].account?.name)
    }

    /** More than Supabase gives in one answer. */
    @Test fun aLongJournal() = test {
        val trader = person(); val one = Phone(); val two = Phone(); val account = account()
        one.ledger.change { it.copy(accounts = listOf(account), trades = (0 until 2300).map { n -> trade(n % 7 - 3, account, Instant.ofEpochSecond(1_790_000_000L + n * 300)) }) }
        one.signIn(trader); two.signIn(trader)
        assertFine(one, two); assertSame(one, two)
        assertEquals(one.trades, two.trades)
    }

    /** A row from a newer app is left alone, not deleted. */
    @Test fun somethingThisVersionCannotRead() = test {
        val trader = person(); val phone = Phone()
        phone.signIn(trader)
        trader.send("rest/v1/rpc/sync_journal", """{"since":0,"changes":[{"kind":"trade","key":"${UUID.randomUUID()}","base":null,"body":{"market":"NQ","side":"long","tag":"aNewReason","result":1,"at":0,"inPlan":true}}],"kinds":["trade"]}""")
        phone.settle(); phone.settle()
        assertFine(phone); assertTrue(phone.trades.isEmpty())
        assertEquals(1, trader.rows("journal_items?kind=eq.trade&body=not.is.null").size)
    }

    // Accounts

    private fun name() = "t_" + UUID.randomUUID().toString().filter { it != '-' }.take(12)

    @Test fun makingAnAccount() = test {
        val phone = Phone(); val username = name(); val email = "$username@example.com"
        fill(phone)
        assertNull(phone.sync.isTaken(username))
        suspend fun make(email: String, password: String = "correct horse", phone: Phone, name: String = username) = phone.sync.signUp(name, email, password)
        fun failed(why: Sync.Problem) = Sync.SignUp.Failed(why)
        assertEquals(failed(Sync.Problem.EasyPassword), make(email, "short", phone))
        assertEquals(failed(Sync.Problem.BadEmail), make("not an email", phone = phone))
        assertEquals(Sync.SignUp.SignedIn, make(email, phone = phone))
        phone.finish()
        assertTrue(phone.sync.isOn && phone.sync.known?.email == email)
        assertEquals(Sync.Problem.Taken, phone.sync.isTaken(username))
        assertEquals(failed(Sync.Problem.EmailTaken), make(email, phone = Phone(), name = name()))
        // A phone that holds someone's journal doesn't make a second account.
        phone.sync.signOut()
        assertEquals(failed(Sync.Problem.SomeoneElse(email)), make("x$email", phone = phone, name = name()))
    }

    @Test fun anAccountThatHasToBeConfirmed() = test {
        val phone = Phone(54322); val username = name(); val email = "$username@example.com"
        assertEquals(Sync.SignUp.CheckEmail, phone.sync.signUp(username, email, "correct horse"))
        assertTrue(!phone.sync.isOn && phone.sync.known == null)
        assertEquals(Sync.Problem.Unconfirmed, phone.sync.signIn(email, "correct horse"))
        open(mail(email))
        assertNull(phone.sync.signIn(email, "correct horse"))
    }

    /** From the phone to the email to the new password, the way the website's page does it. */
    @Test fun aForgottenPassword() = test {
        val trader = person(); val phone = Phone()
        assertNull(phone.sync.forgot(trader.email)); assertNull(phone.sync.forgot("nobody-${trader.email}"))
        val landed = open(mail(trader.email))
        assertTrue(landed.startsWith("http://localhost:5173") && "type=recovery" in landed)
        call("auth/v1/user", """{"password":"battery staple"}""", Regex("access_token=([^&]+)").find(landed)!!.groupValues[1], "PUT")
        assertEquals(Sync.Problem.Wrong, phone.sync.signIn(trader.email, "correct horse"))
        assertNull(phone.sync.signIn(trader.email, "battery staple"))
    }

    @Test fun signingInWithAUsername() = test {
        val username = name(); val trader = person(username); val phone = Phone()
        assertEquals(Sync.Problem.Said("Wrong username or password. You can also sign in with your email."), phone.sync.signIn(username, "wrong"))
        assertNull(phone.sync.signIn(username.uppercase(), "correct horse"))
        phone.finish()
        assertFine(phone); assertEquals(trader.email to trader.id, phone.sync.known!!.let { it.email to it.user })
        assertTrue(phone.kept!!.until > System.currentTimeMillis() + 3_000_000)
    }

    @Test fun deletingTheAccount() = test {
        val trader = person(); val other = person(); val phone = Phone()
        fill(phone); phone.signIn(trader)
        phone.down = true
        assertTrue(!phone.sync.deleteAccount() && phone.sync.isOn)
        phone.down = false
        assertTrue(phone.sync.deleteAccount())
        assertTrue(!phone.sync.isOn && phone.sync.known == null && phone.trades.size == 1)
        assertTrue(other.rows("profiles?select=id&id=eq.${trader.id}").isEmpty())
        assertEquals(1, other.rows("profiles?select=id&id=eq.${other.id}").size)
        assertEquals(Sync.Problem.Wrong, phone.sync.signIn(trader.email, "correct horse"))
        // What stayed on the phone can go into a new account.
        assertEquals(Sync.SignUp.SignedIn, phone.sync.signUp(name(), trader.email, "correct horse"))
        phone.finish()
        assertFine(phone); assertEquals(1, phone.trades.size)
    }

    /** One account can't fill the database. The phone keeps what it has, and says it didn't work. */
    @Test fun aJournalCanBeFull() = test {
        val trader = person(); val phone = Phone()
        fun add(count: Int, prefix: String) = trader.send("rest/v1/journal_items?select=key", (0 until count).joinToString(",", "[", "]") { """{"user_id":"${trader.id}","kind":"week","key":"$prefix$it","body":{}}""" })
        assertTrue("This journal is full" !in add(50_000, "a") && "This journal is full" in add(50_001, "b") && "This journal is full" !in add(49_999, "c"))
        fill(phone); phone.signIn(trader)
        assertEquals(Sync.Trouble.Broken, phone.sync.trouble); assertEquals(1, phone.trades.size)
        assertTrue(phone.sync.deleteAccount())
    }

    // What was on the website

    @Test fun websiteTradesComeDownAndDoNotCount() = test {
        val trader = person(); val phone = Phone(); val id = trader.id
        trader.send("rest/v1/entries", (0 until 1203).joinToString(",", "[", "]") { """{"user_id":"$id","symbol":"NQ","pnl":-250.5,"reflection":"r$it","created_at":"2026-12-${10 + it % 20}T15:00:00.123Z"}""" })
        trader.send("rest/v1/entries", """[{"user_id":"$id","symbol":"ES","trade_context":"backtest"},{"user_id":"$id","symbol":"ES","trade_context":"personal_sim"}]""")
        fill(phone); phone.signIn(trader)
        fun web() = phone.sync.website.trades(phone.trades)
        assertFine(phone)
        assertEquals(1204, web().size); assertEquals(1, web().count { it.result == null }); assertEquals(1, phone.trades.size)
        val before = phone.calls
        phone.settle(); assertEquals(before + 1, phone.calls)
        phone.reopen(); assertEquals(1204, web().size)
        // A trade taken off the phone but shared on the website is the website's now.
        val mine = phone.trades[0]
        trader.send("rest/v1/entries?id=eq.${mine.id}", """{"is_public":true}""", "PATCH")
        phone.ledger.remove(mine); phone.sync.now(everything = true)
        assertTrue(web().any { it.id.equals(mine.id, true) })
        assertTrue(phone.sync.erase() && phone.sync.website.trades(emptyList()).isEmpty())
    }

    @Test fun vaultAccountsAndRulesComeDown() = test {
        val trader = person(); val one = Phone(); val two = Phone(); val id = trader.id
        fun vault(firm: String, type: String, target: Int, max: Int, daily: Int, balance: Int, status: String = "active") =
            """{"user_id":"$id","firm_name":"$firm","account_type":"$type","account_size":50000,"profit_target":$target,"max_drawdown":$max,"daily_drawdown":$daily,"current_balance":$balance,"status":"$status"}"""
        trader.send("rest/v1/prop_accounts", "[${vault("Apex", "50K", 3_000, 5_000, 1_000, 50_700)},${vault("topstep 50K", "Combine", 3_000, 2_000, 2_500, 1)},${vault("Old", "", 1, 1, 1, 1, "failed")}]")
        fun rule(body: String, context: String, pinned: Boolean) = """{"user_id":"$id","body":"$body","context":"$context","is_pinned":$pinned}"""
        trader.send("rest/v1/pinned_rules", "[${rule("Second", "log_trade", true)},${rule("First", "global", true)},${rule("No", "global", false)}]")
        fill(one); one.signIn(trader)
        assertFine(one)
        assertEquals(listOf("First", "Second"), one.sync.website.rules.map { it.body })
        assertEquals(listOf("Topstep 50K Combine", "Apex 50K"), one.ledger.book.accounts.map { it.name })
        // 10% was the website's own guess, so the phone asks instead of trusting it.
        val apex = one.ledger.book.accounts[1]
        assertTrue(apex.rule == LimitRule.unknown && apex.room(day) == null && apex.maxLoss == 0 && apex.target == 3_000 && apex.dailyLoss == 1_000 && apex.balance == 50_700)
        // Told its rules on one phone, and the other phone hears about that instead of the Vault's version.
        one.ledger.update(apex.id) { it.withRule(LimitRule.highestBalance, 2_000, null, 51_000) }
        one.settle(); two.signIn(trader)
        assertEquals(LimitRule.highestBalance, two.ledger.account(apex.id)?.rule); assertSame(one, two)
        // Removed on the phone, it stays removed, also on a phone that is new.
        one.ledger.change { it.copy(accounts = it.accounts.filter { account -> account.id != apex.id }) }
        one.sync.now(everything = true); one.reopen(); one.sync.now(everything = true)
        val three = Phone(); three.signIn(trader)
        assertTrue(one.ledger.account(apex.id) == null && three.ledger.account(apex.id) == null)
    }

    // The mail program, on this machine

    /** The link in the newest email to someone. */
    private suspend fun mail(to: String): String {
        fun get(path: String) = json.parseToJsonElement(web.send(HttpRequest.newBuilder(URI("http://localhost:54324/api/v1/$path")).build(), HttpResponse.BodyHandlers.ofString()).body()).jsonObject
        repeat(50) {
            val found = get("search?query=" + URLEncoder.encode("to:\"$to\"", "UTF-8"))["messages"]!!.jsonArray.firstOrNull()
            if (found != null) return Regex("href=\"([^\"]+)\"").find(get("message/${found.jsonObject["ID"]!!.jsonPrimitive.content}")["HTML"]!!.jsonPrimitive.content)!!.groupValues[1].replace("&amp;", "&")
            delay(100)
        }
        error("No email to $to")
    }

    /** Opens a link from an email and says where on the website it leads. */
    private fun open(link: String) = web.send(HttpRequest.newBuilder(URI(link)).build(), HttpResponse.BodyHandlers.ofString()).headers().firstValue("Location").get()

    private companion object {
        val web: HttpClient = HttpClient.newHttpClient()
        fun call(path: String, body: String?, access: String?, method: String = "POST"): String {
            val request = HttpRequest.newBuilder(URI("http://localhost:54321/$path")).header("Content-Type", "application/json").header("Prefer", "return=representation")
                .method(method, if (body == null) HttpRequest.BodyPublishers.noBody() else HttpRequest.BodyPublishers.ofString(body))
            if (access != null) request.header("Authorization", "Bearer $access")
            return web.send(request.build(), HttpResponse.BodyHandlers.ofString()).body()
        }
    }
}

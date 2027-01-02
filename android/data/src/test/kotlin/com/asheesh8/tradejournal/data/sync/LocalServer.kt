package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.io.IOException
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.time.Instant
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assume
import org.junit.Before

/**
 * A throwaway copy of the server on this machine, started by android/ci/server.sh. Tests that need it are left out
 * without it. Every test makes its own traders.
 */
abstract class LocalServer {
    protected val main = Executors.newSingleThreadExecutor().asCoroutineDispatcher()
    protected val scope = CoroutineScope(SupervisorJob() + main)
    protected val day = TradingDay.at()

    protected fun test(run: suspend () -> Unit) = runBlocking(main) { run() }

    @Before fun onlyWithTheLocalServer() = Assume.assumeTrue(System.getenv("LOCAL_SERVER") == "yes")

    protected inner class Phone(private val port: Int = 54321) {
        val folder: File = Files.createTempDirectory("phone").toFile()
        var down = false
        var kept: Server.Session? = null
        var calls = 0
        var before: (suspend () -> Unit)? = null
        lateinit var store: CheckInStore
        lateinit var ledger: Ledger
        lateinit var sync: Sync

        init {
            reopen()
        }

        /** The app was closed and opened again. */
        fun reopen() {
            val server =
                Server("http://localhost:$port", System.getenv("ANON") ?: "local") { request ->
                    if (down) throw IOException("No connection")
                    calls++
                    if ("sync_journal" in request.address)
                        before?.let {
                            before = null
                            it()
                        }
                    // Java on a computer can't send a PATCH this way. Android can, and the phones' own tests check it.
                    if (request.method == "PATCH") patch(request) else Server.overTheNetwork(request)
                }
            val secrets =
                object : Secrets {
                    override fun read() = kept

                    override fun save(value: Server.Session?) = true.also { kept = value }
                }
            store = CheckInStore(File(folder, "check-ins.json"))
            ledger = Ledger(File(folder, "ledger.json"))
            sync = Sync(server, File(folder, "account.json"), secrets, store, ledger, scope)
        }

        val trades
            get() = ledger.book.trades

        suspend fun settle() = sync.now()

        suspend fun signIn(trader: Person) {
            assertNull(sync.signIn(trader.email, "correct horse"))
            finish()
        }

        /** The first copy starts by itself after signing in. */
        suspend fun finish() {
            delay(50)
            while (sync.busy) delay(20)
            sync.now()
        }
    }

    protected fun account(name: String = "Topstep 50K Combine") =
        PropAccount.new(name, 50_000, 2_000, LimitRule.HighestClose, lock = 50_000, balance = 50_200, highest = 51_500)

    protected fun trade(result: Int, account: PropAccount? = null, at: Instant = Clock.now) =
        Trade(
            at = at,
            result = result,
            side = Side.Short,
            market = "MNQ",
            account = account?.id,
            inPlan = false,
            tag = Tag.GettingBack,
            note = "too early",
        )

    protected fun checkIn(loss: Int = 300, at: Instant = Clock.now) =
        CheckIn(
            day,
            Sleep.SevenPlus,
            Mood.Calm,
            Push.Nothing,
            Argument.No,
            body = Body.High,
            keptGoingAfterBody = true,
            account = Account("Topstep 50K Combine", 700),
            stop = Stop(loss, 3),
            setup = Setup.OpeningRange,
            promise = Promise.WalkAway,
            signedAt = at,
        )

    protected fun fill(phone: Phone): PropAccount {
        val account = account()
        phone.ledger.change { it.copy(accounts = listOf(account)) }
        phone.ledger.add(trade(-100, account), Promise.WalkAway)
        phone.ledger.add(Money(kind = MoneyKind.Fee, amount = 95, account = account.name))
        phone.ledger.close(Closing(day.previous, traded = false, note = "wait", signedAt = Clock.now))
        phone.ledger.change { it.copy(weeks = listOf(WeekNote(day.week[0], change = "two trades"))) }
        phone.store.sign(checkIn())
        return account
    }

    protected fun assertSame(a: Phone, b: Phone, checkIns: Boolean = false) =
        assertEquals(
            SyncedItems(a.store.signed.takeIf { checkIns }, a.ledger.book).items,
            SyncedItems(b.store.signed.takeIf { checkIns }, b.ledger.book).items,
        )

    protected fun assertFine(vararg phones: Phone) = phones.forEach { assertNull(it.sync.trouble) }

    private fun patch(request: Server.Request): Server.Answer {
        val asked =
            HttpRequest.newBuilder(URI(request.address))
                .method(request.method, HttpRequest.BodyPublishers.ofString(request.body.orEmpty()))
        request.headers.forEach { (name, value) -> asked.header(name, value) }
        return web.send(asked.build(), HttpResponse.BodyHandlers.ofString()).let {
            Server.Answer(it.statusCode(), it.body())
        }
    }

    protected class Person(val email: String, val id: String, val access: String) {
        fun rows(query: String, visitor: Boolean = false) =
            json
                .parseToJsonElement(call("rest/v1/$query", null, if (visitor) null else access, "GET"))
                .let { it as? JsonArray }
                .orEmpty()
                .map { it.jsonObject }

        fun send(path: String, body: String?, method: String = "POST") = call(path, body, access, method)
    }

    protected fun person(username: String? = null): Person {
        val email = "${UUID.randomUUID()}@example.com"
        val made =
            json
                .parseToJsonElement(
                    call(
                        "auth/v1/signup",
                        """{"email":"$email","password":"correct horse","data":{${username?.let { "\"username\":\"$it\"" }.orEmpty()}}}""",
                        null,
                    )
                )
                .jsonObject
        return Person(
            email,
            made["user"]!!.jsonObject["id"]!!.jsonPrimitive.content,
            made["access_token"]!!.jsonPrimitive.content,
        )
    }

    protected companion object {
        val web: HttpClient = HttpClient.newHttpClient()

        fun call(path: String, body: String?, access: String?, method: String = "POST"): String {
            val request =
                HttpRequest.newBuilder(URI("http://localhost:54321/$path"))
                    .header("Content-Type", "application/json")
                    .header("Prefer", "return=representation")
                    .method(
                        method,
                        if (body == null) HttpRequest.BodyPublishers.noBody()
                        else HttpRequest.BodyPublishers.ofString(body),
                    )
            if (access != null) request.header("Authorization", "Bearer $access")
            return web.send(request.build(), HttpResponse.BodyHandlers.ofString()).body()
        }
    }
}

package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.TradingDay
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.runBlocking

/** Two phones each have an account called Apex. When the other phone's arrives, the one here becomes "Apex #2". */
class SameNameTest {
    private val accountHere = apex(balance = 50_000, maxLoss = 2_000)
    private val accountArriving = apex(balance = 25_000, maxLoss = 1_000)
    private val ledger = Ledger(null)

    @Test
    fun aPayoutStaysWithItsAccount() {
        ledger.change { it.copy(accounts = listOf(accountHere)) }
        ledger.add(Money(kind = MoneyKind.Payout, amount = 500, account = "Apex"))
        assertEquals(49_500, ledger.account(accountHere.id)?.balance)

        receiveTheOtherAccount()

        assertEquals("Apex #2", ledger.account(accountHere.id)?.name)
        assertEquals("Apex #2", ledger.book.money.single().account)
        ledger.remove(ledger.book.money.single())
        assertEquals(50_000, ledger.account(accountHere.id)?.balance)
        assertEquals(25_000, ledger.account(accountArriving.id)?.balance)
    }

    /**
     * Otherwise opening the check-in again would hand over the morning's room twice, and the day's losses would be
     * gone.
     */
    @Test
    fun theCheckInsRoomIsNotTakenTwice() {
        ledger.useRoomFromCheckIn(Account("Apex", 2_000))
        val id = ledger.book.accounts.single().id
        ledger.add(Trade(result = -300, account = id), promise = null)
        val roomAfterTheLoss = ledger.account(id)?.room(TradingDay.at())

        receiveTheOtherAccount()
        ledger.useRoomFromCheckIn(Account("Apex #2", 2_000))

        assertEquals(roomAfterTheLoss, ledger.account(id)?.room(TradingDay.at()))
    }

    private fun apex(balance: Int, maxLoss: Int) =
        PropAccount(
            name = "Apex",
            start = balance,
            maxLoss = maxLoss,
            rule = LimitRule.Fixed,
            balance = balance,
            mark = balance,
            day = TradingDay.at(),
            typedAt = Clock.now,
        )

    /** Signs in to an account that holds [accountArriving], and lets the phone catch up. */
    private fun receiveTheOtherAccount() = runBlocking {
        val key = accountArriving.id.lowercase()
        val body = SyncedItems.text(PropAccount.serializer(), accountArriving)
        val firstAnswer = """{"rev":1,"items":[{"kind":"account","key":"$key","rev":1,"body":$body}]}"""
        val laterAnswer = """{"rev":1,"items":[]}"""
        var hasAnswered = false
        val server =
            Server("https://pit.example/", "key") { request ->
                val answer =
                    when {
                        "sync_journal" !in request.address -> "[]"
                        hasAnswered -> laterAnswer
                        else -> firstAnswer.also { hasAnswered = true }
                    }
                Server.Answer(200, answer)
            }
        val session = Server.Session("ME", "a@example.com", "access", "refresh", Long.MAX_VALUE)
        val secrets =
            object : Secrets {
                override fun read() = session

                override fun save(value: Server.Session?) = true
            }
        val file = File(Files.createTempDirectory("same-name").toFile(), "account.json")
        file.writeText("""{"user":"ME","email":"a@example.com"}""")
        Sync(server, file, secrets, CheckInStore(null), ledger, CoroutineScope(coroutineContext)).now()
    }
}

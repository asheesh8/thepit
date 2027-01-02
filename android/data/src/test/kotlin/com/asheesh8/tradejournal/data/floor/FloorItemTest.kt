package com.asheesh8.tradejournal.data.floor

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.sync.Secrets
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.Clock
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.runBlocking

/** What the app makes of the server's answers, without a server. */
class FloorItemTest {
    private fun feed(answer: String): List<FloorItem> = runBlocking {
        val folder: File = Files.createTempDirectory("floor").toFile()
        val session = Server.Session("ME", "a@example.com", "access", "refresh", Long.MAX_VALUE)
        val secrets =
            object : Secrets {
                override fun read() = session

                override fun save(value: Server.Session?) = true
            }
        File(folder, "account.json").writeText("""{"user":"ME","email":"a@example.com"}""")
        val sync =
            Sync(
                Server("https://pit.example/", "key") { Server.Answer(200, answer) },
                File(folder, "account.json"),
                secrets,
                CheckInStore(null),
                Ledger(null),
                CoroutineScope(coroutineContext),
            )
        LiveFloorService(sync).feed()
    }

    private fun item(more: String) = """{"kind":"post","id":"1","at":0,"by":"2","name":"bo"$more}"""

    @Test
    fun onlyOurOwnPicturesLoad() {
        val ours = "https://pit.example/storage/v1/object/public/avatars/a.jpg"
        assertEquals(
            ours,
            feed("[${item(""","picture":"$ours","photo":"$ours"""")}]").single().let {
                assertEquals(ours, it.photo)
                it.picture
            },
        )
        for (other in
            listOf(
                "https://elsewhere.example/a.jpg",
                "https://pit.example.evil.example/storage/v1/object/public/a.jpg",
                "https://pit.example/storage/v1/object/public/../../x",
                "",
            )) assertEquals(
            listOf(null, null),
            feed("[${item(""","picture":"$other","photo":"$other"""")}]").single().let { listOf(it.picture, it.photo) },
        )
    }

    @Test
    fun oneOddThingDoesNotEmptyTheFeed() {
        val items =
            feed(
                """[${item(""","body":null,"replies":null""")},{"kind":"something new","id":"3"},${item(""","result":900000000000,"colour":"red"""")}]"""
            )
        assertEquals(listOf("", ""), items.map { it.body })
        assertEquals(900_000_000_000, items[1].result)
    }

    @Test
    fun whatATraderSaid() {
        fun says(
            result: Long?,
            tags: List<String>?,
            side: String? = "long",
            market: String? = "MES",
            practice: Boolean? = false,
        ) =
            FloorItem(
                    FloorItem.Kind.Trade,
                    "1",
                    Clock.now,
                    "2",
                    "bo",
                    result = result,
                    tags = tags,
                    side = side,
                    symbol = market,
                    practice = practice,
                )
                .sentence
                .joinToString(" ") { it.text }
                .replace('\u00A0', ' ')
        assertEquals("I made $1,220 long MES. It was in my plan.", says(1_220, listOf("planned")))
        assertEquals(
            "I broke even long MES. It was not in my plan. I was scared of missing it and went too big.",
            says(0, listOf("planned", "fomo", "oversized", "hesitated")),
        )
        assertEquals("In a backtest, I traded a trade.", says(null, null, "flat", "", true))
    }

    @Test
    fun whatItsBlockSays() {
        fun trade(tags: List<String>?, side: String? = "short", market: String? = "MNQ") =
            FloorItem(
                FloorItem.Kind.Trade,
                "1",
                Clock.now,
                "2",
                "bo",
                result = -150,
                tags = tags,
                side = side,
                symbol = market,
            )
        assertEquals(
            listOf("Short MNQ", "chased it", "Went too big."),
            trade(listOf("unplanned", "chased", "oversized")).let { listOf(it.what, it.fault, it.more) },
        )
        // In the plan there is no fault to give, and what else they marked is still said.
        assertEquals(
            listOf("MNQ", null, "Got a clean entry."),
            trade(listOf("planned", "clean_entry"), side = "flat").let { listOf(it.what, it.fault, it.more) },
        )
        assertEquals(
            listOf(null, null, null),
            trade(null, side = null, market = null).let { listOf(it.what, it.fault, it.more) },
        )
    }

    @Test
    fun onlyALongPostIsCutShort() {
        fun post(body: String) = FloorItem(FloorItem.Kind.Post, "1", Clock.now, "2", "bo", body = body).beginning
        assertEquals(null, post("No trade is a trade."))
        val cut = post("one two three ".repeat(40))!!
        assertTrue(cut.length <= 241 && cut.endsWith("…") && !cut.endsWith(" …"), cut)
    }
}

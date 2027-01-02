package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.sync.Secret
import com.asheesh8.tradejournal.data.sync.Secrets
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.json
import java.io.IOException
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

class PhoneReachTest {
    /** A phone that can lose its connection, and a server that only notes what it was asked. */
    private class Phone(var signedIn: Server.Session?) {
        val heard = mutableListOf<String>()
        var hasConnection = true
        var goodbye: Goodbye? = null
        var isLineOpen = false
        private val folder = Files.createTempDirectory("reach").toFile()

        private val signIn =
            object : Secrets {
                override fun read() = signedIn

                override fun save(value: Server.Session?) = true.also { signedIn = value }
            }
        private val unsaid =
            object : Secret<Goodbye> {
                override fun read() = goodbye

                override fun save(value: Goodbye?) = true.also { goodbye = value }
            }
        private val line =
            object : MessageLine {
                override fun open() {
                    isLineOpen = true
                }

                override fun close() {
                    isLineOpen = false
                }
            }
        lateinit var sync: Sync
        lateinit var reach: PhoneReach

        init {
            val known = Sync.Known("ann", "ann@example.com")
            val text = json.encodeToString(Sync.Known.serializer(), known)
            folder.resolve("account.json").writeText(text)
            openApp()
        }

        fun openApp() {
            val server = Server("http://server", "key", ::answer)
            val file = folder.resolve("account.json")
            val scope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob())
            sync = Sync(server, file, signIn, CheckInStore(null), Ledger(null), scope)
            reach = PhoneReach(sync, line, unsaid, "com.example.app", isTest = true)
        }

        private fun answer(request: Server.Request): Server.Answer {
            if (!hasConnection) throw IOException("No connection")
            val asked = request.address.substringAfterLast('/').substringBefore('?')
            val by = request.headers["Authorization"]?.removePrefix("Bearer ").orEmpty()
            val body = json.parseToJsonElement(request.body ?: "{}").jsonObject
            val address = body["p_token"]?.jsonPrimitive?.content.orEmpty()
            heard += listOf(asked, address, by).filter { it.isNotEmpty() }.joinToString(" ")
            return Server.Answer(200, if (asked == "token") RENEWED else "{}")
        }

        private companion object {
            const val RENEWED =
                """{"user":{"id":"ann"},"access_token":"renewed","refresh_token":"r2","expires_in":3600}"""
        }
    }

    private fun session(user: String = "ann", until: Long = Long.MAX_VALUE) =
        Server.Session(user, "$user@example.com", "$user-access", "$user-refresh", until)

    @Test
    fun theServerHearsTheAddressOncePerOpening() = runBlocking {
        val phone = Phone(session())
        phone.reach.open()
        assertEquals(true, phone.isLineOpen)
        assertEquals(emptyList(), phone.heard, "Google hasn't given an address yet")
        repeat(2) { phone.reach.moveTo("here") }
        phone.reach.open()
        assertEquals(listOf("register_device here ann-access"), phone.heard)
        phone.reach.moveTo("there")
        assertEquals("register_device there ann-access", phone.heard.last())
    }

    @Test
    fun aPhoneNobodySignedInOnAsksForNothing() = runBlocking {
        val phone = Phone(signedIn = null)
        phone.reach.open()
        phone.reach.moveTo("here")
        assertEquals(false, phone.isLineOpen)
        assertEquals(emptyList(), phone.heard)
    }

    @Test
    fun signingOutForgetsThePhoneBeforeTheSignInEnds() = runBlocking {
        val phone = Phone(session())
        phone.reach.moveTo("here")
        phone.heard.clear()
        phone.reach.open()
        phone.sync.signOut()
        assertEquals(listOf("forget_device here ann-access", "logout ann-access"), phone.heard)
        assertEquals(false, phone.isLineOpen)
        assertNull(phone.goodbye)
    }

    @Test
    fun signingOutWithoutAConnectionIsSaidLater() = runBlocking {
        val phone = Phone(session())
        phone.reach.moveTo("here")
        phone.hasConnection = false
        phone.sync.signOut()
        assertEquals("here", phone.goodbye?.address)
        phone.openApp()
        assertFailsWith<Server.Failure.Unreachable> { phone.reach.open() }

        phone.hasConnection = true
        phone.heard.clear()
        phone.reach.open()
        assertEquals(listOf("forget_device here ann-access", "logout ann-access"), phone.heard)
        assertNull(phone.goodbye)
        phone.reach.open()
        assertEquals(2, phone.heard.size, "It is said once")
    }

    @Test
    fun anOldSignInIsRenewedToSayGoodbye() = runBlocking {
        val phone = Phone(signedIn = null)
        phone.goodbye = Goodbye(session(until = 0), "here")
        phone.reach.open()
        assertEquals(listOf("token", "forget_device here renewed", "logout renewed"), phone.heard)
    }

    @Test
    fun theNextTraderIsHeardAfterTheGoodbye() = runBlocking {
        val phone = Phone(session())
        phone.goodbye = Goodbye(session("bo"), "here")
        phone.reach.moveTo("here")
        val expected =
            listOf(
                "forget_device here bo-access",
                "logout bo-access",
                "register_device here ann-access",
            )
        assertEquals(expected, phone.heard)
    }

    @Test
    fun aMessageSaysWhoAndWhere() {
        val data = mapOf("how" to "tell", "room" to "r", "name" to "bo", "title" to "", "body" to "Hi")
        assertEquals(PushedMessage("r", "bo", "Hi"), PushedMessage.of(data))
        assertEquals("bo in Desk", PushedMessage.of(data + ("title" to "Desk"))?.title)
        assertNull(PushedMessage.of(data + ("how" to "ring")))
        assertNull(PushedMessage.of(emptyMap()))
        assertNull(PushedRing.findRoom(data))
        assertEquals("r", PushedRing.findRoom(data + ("how" to "ring")))
    }
}

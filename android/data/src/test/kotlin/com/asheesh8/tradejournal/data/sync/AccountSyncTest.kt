package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.net.URI
import java.net.URLEncoder
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.util.UUID
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.delay
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Making an account, signing in and out, and losing one. */
class AccountSyncTest : LocalServer() {
    @Test
    fun signingIn() = test {
        val trader = person()
        val other = person()
        val phone = Phone()
        assertEquals(SignInProblem.Wrong, phone.sync.signIn(trader.email, "wrong"))
        phone.down = true
        assertEquals(SignInProblem.Offline, phone.sync.signIn(trader.email, "correct horse"))
        phone.down = false
        fill(phone)
        phone.signIn(trader)
        phone.sync.signOut()
        assertTrue(!phone.sync.isOn && phone.kept == null && phone.trades.size == 1)
        // One trader's journal never goes into another's account.
        assertEquals(SignInProblem.SomeoneElse(trader.email), phone.sync.signIn(other.email, "correct horse"))
        assertTrue(other.rows("journal_items?select=key").isEmpty())
        phone.ledger.add(trade(5), null)
        phone.signIn(trader)
        assertEquals(2, trader.rows("entries?select=id&user_id=eq.${trader.id}").size)
    }

    @Test
    fun anOldSignInIsRenewedAndAnEndedOneSaysSo() = test {
        val trader = person()
        val phone = Phone()
        fill(phone)
        phone.signIn(trader)
        val first = phone.kept!!
        phone.kept = first.copy(until = 0)
        phone.reopen()
        phone.settle()
        assertFine(phone)
        assertTrue(phone.kept!!.refresh != first.refresh)
        // The server says no to a sign-in that looked fine.
        phone.kept = phone.kept!!.copy(access = "not.a.token")
        phone.reopen()
        phone.settle()
        assertFine(phone)
        assertTrue(phone.kept!!.access != "not.a.token")
        phone.kept = phone.kept!!.copy(refresh = "gone", until = 0)
        phone.reopen()
        phone.settle()
        assertTrue(phone.sync.trouble == Sync.Trouble.SignedOut && !phone.sync.isOn && phone.trades.size == 1)
        phone.signIn(trader)
        assertFine(phone)
    }

    @Test
    fun aFreshInstallStartsSignedOut() = test {
        val phone = Phone()
        phone.signIn(person())
        File(phone.folder, "account.json").delete()
        phone.reopen()
        assertTrue(!phone.sync.isOn && phone.kept == null)
    }

    private fun name() = "t_" + UUID.randomUUID().toString().filter { it != '-' }.take(12)

    @Test
    fun makingAnAccount() = test {
        val phone = Phone()
        val username = name()
        val email = "$username@example.com"
        fill(phone)
        assertNull(phone.sync.isTaken(username))
        suspend fun make(email: String, password: String = "correct horse", phone: Phone, name: String = username) =
            phone.sync.signUp(name, email, password)
        fun failed(why: SignInProblem) = SignUp.Failed(why)
        assertEquals(failed(SignInProblem.EasyPassword), make(email, "short", phone))
        assertEquals(failed(SignInProblem.BadEmail), make("not an email", phone = phone))
        assertEquals(SignUp.SignedIn, make(email, phone = phone))
        phone.finish()
        assertTrue(phone.sync.isOn && phone.sync.known?.email == email)
        assertEquals(SignInProblem.Taken, phone.sync.isTaken(username))
        assertEquals(failed(SignInProblem.EmailTaken), make(email, phone = Phone(), name = name()))
        // A phone that holds someone's journal doesn't make a second account.
        phone.sync.signOut()
        assertEquals(failed(SignInProblem.SomeoneElse(email)), make("x$email", phone = phone, name = name()))
    }

    @Test
    fun anAccountThatHasToBeConfirmed() = test {
        val phone = Phone(54322)
        val username = name()
        val email = "$username@example.com"
        assertEquals(SignUp.CheckEmail, phone.sync.signUp(username, email, "correct horse"))
        assertTrue(!phone.sync.isOn && phone.sync.known == null)
        assertEquals(SignInProblem.Unconfirmed, phone.sync.signIn(email, "correct horse"))
        open(mail(email))
        assertNull(phone.sync.signIn(email, "correct horse"))
    }

    /** From the phone to the email to the new password, the way the website's page does it. */
    @Test
    fun aForgottenPassword() = test {
        val trader = person()
        val phone = Phone()
        assertNull(phone.sync.forgot(trader.email))
        assertNull(phone.sync.forgot("nobody-${trader.email}"))
        val landed = open(mail(trader.email))
        assertTrue(landed.startsWith("http://localhost:5173") && "type=recovery" in landed)
        call(
            "auth/v1/user",
            """{"password":"battery staple"}""",
            Regex("access_token=([^&]+)").find(landed)!!.groupValues[1],
            "PUT",
        )
        assertEquals(SignInProblem.Wrong, phone.sync.signIn(trader.email, "correct horse"))
        assertNull(phone.sync.signIn(trader.email, "battery staple"))
    }

    @Test
    fun signingInWithAUsername() = test {
        val username = name()
        val trader = person(username)
        val phone = Phone()
        assertEquals(
            SignInProblem.Said("Wrong username or password. You can also sign in with your email."),
            phone.sync.signIn(username, "wrong"),
        )
        assertNull(phone.sync.signIn(username.uppercase(), "correct horse"))
        phone.finish()
        assertFine(phone)
        assertEquals(trader.email to trader.id, phone.sync.known!!.let { it.email to it.user })
        assertTrue(phone.kept!!.until > System.currentTimeMillis() + 3_000_000)
    }

    @Test
    fun deletingTheAccount() = test {
        val trader = person()
        val other = person()
        val phone = Phone()
        fill(phone)
        phone.signIn(trader)
        phone.down = true
        assertTrue(!phone.sync.deleteAccount() && phone.sync.isOn)
        phone.down = false
        assertTrue(phone.sync.deleteAccount())
        assertTrue(!phone.sync.isOn && phone.sync.known == null && phone.trades.size == 1)
        assertTrue(other.rows("profiles?select=id&id=eq.${trader.id}").isEmpty())
        assertEquals(1, other.rows("profiles?select=id&id=eq.${other.id}").size)
        assertEquals(SignInProblem.Wrong, phone.sync.signIn(trader.email, "correct horse"))
        // What stayed on the phone can go into a new account.
        assertEquals(SignUp.SignedIn, phone.sync.signUp(name(), trader.email, "correct horse"))
        phone.finish()
        assertFine(phone)
        assertEquals(1, phone.trades.size)
    }

    /** The link in the newest email to someone. */
    private suspend fun mail(to: String): String {
        fun get(path: String) =
            json
                .parseToJsonElement(
                    web.send(
                            HttpRequest.newBuilder(URI("http://localhost:54324/api/v1/$path")).build(),
                            HttpResponse.BodyHandlers.ofString(),
                        )
                        .body()
                )
                .jsonObject
        repeat(50) {
            val found =
                get("search?query=" + URLEncoder.encode("to:\"$to\"", "UTF-8"))["messages"]!!.jsonArray.firstOrNull()
            if (found != null)
                return Regex("href=\"([^\"]+)\"")
                    .find(
                        get("message/${found.jsonObject["ID"]!!.jsonPrimitive.content}")["HTML"]!!.jsonPrimitive.content
                    )!!
                    .groupValues[1]
                    .replace("&amp;", "&")
            delay(100)
        }
        error("No email to $to")
    }

    /** Opens a link from an email and says where on the website it leads. */
    private fun open(link: String) =
        web.send(HttpRequest.newBuilder(URI(link)).build(), HttpResponse.BodyHandlers.ofString())
            .headers()
            .firstValue("Location")
            .get()
}

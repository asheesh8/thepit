package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.rules.json
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** The few things the app asks of ThePit's server. */
class Server(
    internal val address: String,
    /** The publishable key, the same one the website carries. */
    internal val key: String,
    private val send: suspend (Request) -> Answer = ::overTheNetwork,
) {
    class Request(
        val address: String,
        val method: String,
        val headers: Map<String, String>,
        val body: String?,
        /** A picture, in place of words. */
        val picture: ByteArray? = null,
        /** How long to wait for the answer. */
        val patienceMillis: Int = 30_000,
    )

    class Answer(val status: Int, val body: String)

    @Serializable
    data class Session(
        val user: String,
        val email: String,
        val access: String,
        val refresh: String,
        /** In milliseconds. */
        val until: Long,
    )

    sealed class Failure : Exception() {
        /** No connection, or the server is having trouble. Trying later can work. */
        class Unreachable : Failure()

        /** The sign-in has ended, or the password was wrong. */
        class Refused : Failure()

        /** The server said no, and it won't work by trying again. The status and the code say why. */
        class TurnedDown(val status: Int, val code: String = "") : Failure() {
            override val message
                get() = "$status $code"
        }

        /** What was asked for isn't there, or isn't for this trader to see. */
        class NotThere : Failure()

        /** The server answered with something this version can't read. */
        class Unreadable : Failure()

        /** What came back couldn't be saved on the phone. */
        class NotSaved : Failure()

        /** The server said why, in words for the trader. */
        class Said(val words: String) : Failure()
    }

    data class Change(val key: SyncedItems.Key, val base: Int?, val body: String?)

    class Reply(val rev: Int, val items: List<SyncedItems.Row>)

    // Signing in

    suspend fun signIn(email: String, password: String) =
        token("password", words("email" to email, "password" to password))

    /** Names are looked up by the server, which never says whose email goes with one. */
    suspend fun signInAs(username: String, password: String): Session {
        val tokens =
            ask("functions/v1/sign-in", words("username" to username, "password" to password)).read {
                it.jsonObject.getValue("refresh_token").jsonPrimitive.content
            }
        // The reply has no email or end time in it. Renewing once gives both.
        return token("refresh_token", words("refresh_token" to tokens))
    }

    suspend fun refresh(session: Session) = token("refresh_token", words("refresh_token" to session.refresh))

    suspend fun signOut(session: Session) {
        try {
            ask("auth/v1/logout?scope=local", "{}", session)
        } catch (_: Failure) {}
    }

    private suspend fun token(grant: String, body: String) =
        session(ask("auth/v1/token?grant_type=$grant", body)) ?: throw Failure.Unreadable()

    private fun session(text: String): Session? =
        try {
            text.read { reply ->
                fun word(name: String) = reply.jsonObject.getValue(name).jsonPrimitive
                val user = reply.jsonObject.getValue("user").jsonObject
                Session(
                    user.getValue("id").jsonPrimitive.content,
                    user["email"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                    word("access_token").content,
                    word("refresh_token").content,
                    System.currentTimeMillis() + (word("expires_in").double * 1000).toLong(),
                )
            }
        } catch (_: Failure.Unreadable) {
            null
        }

    // New accounts

    suspend fun isTaken(username: String) =
        ask("rest/v1/profiles?select=id&username=eq.$username", null, method = "GET").read { it.jsonArray.isNotEmpty() }

    /** Null when the trader has to open a link in their email first. */
    suspend fun signUp(username: String, email: String, password: String): Session? =
        session(
            ask(
                "auth/v1/signup",
                """{"email":${quoted(email)},"password":${quoted(password)},"data":${words("username" to username)}}""",
            )
        )

    /** Sends a link. The new password is chosen on the website, where the link opens. */
    suspend fun forgot(email: String) {
        ask("auth/v1/recover", words("email" to email))
    }

    suspend fun deleteAccount(session: Session) {
        ask("functions/v1/delete-account", "{}", session)
    }

    // The journal

    suspend fun sync(since: Int, changes: List<Change>, kinds: List<SyncedItems.Kind>, session: Session): Reply {
        val rows =
            changes.joinToString(",") {
                """{"kind":"${it.key.kind.key}","key":${quoted(it.key.key)},"base":${it.base},"body":${it.body}}"""
            }
        val text =
            ask(
                "rest/v1/rpc/sync_journal",
                """{"since":$since,"changes":[$rows],"kinds":[${kinds.joinToString(",") { "\"${it.key}\"" }}]}""",
                session,
            )
        return withContext(Dispatchers.Default) {
            text.read { reply ->
                Reply(
                    reply.jsonObject.getValue("rev").jsonPrimitive.int,
                    reply.jsonObject.getValue("items").jsonArray.map { SyncedItems.Row(it.jsonObject) },
                )
            }
        }
    }

    /** Empties the trader's journal in their account. */
    suspend fun erase(session: Session) {
        ask("rest/v1/rpc/erase_journal", "{}", session)
    }

    /** Takes one kind of thing out of the account, and leaves it on every phone. */
    suspend fun forget(kind: SyncedItems.Kind, session: Session) {
        ask("rest/v1/journal_items?kind=eq.${kind.key}", null, session, "DELETE")
    }

    /** Where every picture on the server starts. */
    val pictures
        get() = "${address.trimEnd('/')}/storage/v1/object/public/"

    suspend fun upload(picture: ByteArray, path: String, session: Session) {
        ask(path, null, session, picture = picture)
    }

    suspend fun ask(
        path: String,
        body: String?,
        session: Session? = null,
        method: String = "POST",
        prefer: String? = null,
        picture: ByteArray? = null,
    ): String {
        val headers = buildMap {
            put("Content-Type", if (picture != null) "image/jpeg" else "application/json")
            put("apikey", key)
            prefer?.let { put("Prefer", it) }
            session?.let { put("Authorization", "Bearer ${it.access}") }
        }
        val answer =
            try {
                send(Request("${address.trimEnd('/')}/$path", method, headers, body, picture))
            } catch (stop: CancellationException) {
                throw stop
            } catch (_: Exception) {
                throw Failure.Unreachable()
            }
        val status = answer.status
        if (status in 200..299) return answer.body
        val problem =
            try {
                json.parseToJsonElement(answer.body) as? JsonObject
            } catch (_: IllegalArgumentException) {
                null
            }
        val code = (problem?.get("error_code") as? JsonPrimitive)?.contentOrNull
        val said = (problem?.get("error") as? JsonPrimitive)?.contentOrNull
        throw when {
            status in 400..499 && path.startsWith("functions/v1/sign-in") && said != null -> Failure.Said(said)
            status == 400 && code == "email_not_confirmed" -> Failure.TurnedDown(400, code)
            // Supabase answers a wrong password and an ended sign-in with 400.
            status == 400 && path.startsWith("auth/v1/token") || status == 401 || status == 403 -> Failure.Refused()
            // The website's limits on how fast anyone can post.
            status == 400 && "too fast" in answer.body -> Failure.TurnedDown(429)
            status == 429 && code != null -> Failure.TurnedDown(429, code)
            status == 408 || status == 429 || status >= 500 -> Failure.Unreachable()
            else -> Failure.TurnedDown(status, code.orEmpty())
        }
    }

    /** The server's answer as it is, for a request where each status means something of its own. */
    internal suspend fun post(path: String, body: String, session: Session, patienceMillis: Int): Answer {
        val headers =
            mapOf("Content-Type" to "application/json", "apikey" to key, "Authorization" to "Bearer ${session.access}")
        val request = Request("${address.trimEnd('/')}/$path", "POST", headers, body, patienceMillis = patienceMillis)
        try {
            return send(request)
        } catch (stop: CancellationException) {
            throw stop
        } catch (_: Exception) {
            throw Failure.Unreachable()
        }
    }

    companion object {
        private fun quoted(text: String) = JsonPrimitive(text).toString()

        private fun words(vararg words: Pair<String, String>) =
            JsonObject(words.associate { it.first to JsonPrimitive(it.second) }).toString()

        /** An answer that isn't what was asked for is the server's fault, not the connection's. */
        internal fun <T> String.read(what: (kotlinx.serialization.json.JsonElement) -> T): T =
            try {
                what(json.parseToJsonElement(this))
            } catch (_: IllegalArgumentException) {
                throw Failure.Unreadable()
            } catch (_: NoSuchElementException) {
                throw Failure.Unreadable()
            }

        /** A picture anyone with its address can see. Nothing about this trader goes along. */
        suspend fun picture(address: String): ByteArray? =
            withContext(Dispatchers.IO) {
                try {
                    val connection = URL(address).openConnection() as HttpURLConnection
                    try {
                        connection.connectTimeout = 30_000
                        connection.readTimeout = 30_000
                        // Only from our own server, so it may not point anywhere else either.
                        connection.instanceFollowRedirects = false
                        if (connection.responseCode == 200 && connection.contentLengthLong <= LARGEST)
                            connection.inputStream.use { it.readBytes() }
                        else null
                    } finally {
                        connection.disconnect()
                    }
                } catch (_: IOException) {
                    null
                }
            }

        private const val LARGEST = 20_000_000L

        suspend fun overTheNetwork(request: Request): Answer =
            withContext(Dispatchers.IO) {
                val connection = URL(request.address).openConnection() as HttpURLConnection
                try {
                    connection.requestMethod = request.method
                    connection.connectTimeout = 30_000
                    connection.readTimeout = request.patienceMillis
                    request.headers.forEach(connection::setRequestProperty)
                    (request.picture ?: request.body?.toByteArray())?.let { bytes ->
                        connection.doOutput = true
                        connection.outputStream.use { it.write(bytes) }
                    }
                    val status = connection.responseCode
                    Answer(
                        status,
                        (if (status < 400) connection.inputStream else connection.errorStream)
                            ?.use { it.readBytes().decodeToString() }
                            .orEmpty(),
                    )
                } finally {
                    connection.disconnect()
                }
            }
    }
}

/** Something only this app can read. */
interface Secret<T : Any> {
    fun read(): T?

    /** Null takes it out. False when it couldn't be written. */
    fun save(value: T?): Boolean
}

/** Where the sign-in is kept. The password itself is never kept. */
typealias Secrets = Secret<Server.Session>

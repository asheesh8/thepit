package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.sync.Secret
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.read
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Google's line to this phone. It hands the phone an address, where messages arrive. */
interface MessageLine {
    /** The address comes by itself a moment later, through [PhoneReach.moveTo]. */
    fun open()

    /** Nothing arrives here any more, whoever still knows the address. */
    fun close()
}

/** What a phone that signed out still has to tell the server, and the sign-in to say it with. */
@Serializable
data class Goodbye(
    val session: Server.Session,
    /** Null when the server never had one. */
    val address: String? = null,
)

/**
 * Lets the server reach this phone while the app is closed. Only when someone is signed in: a phone that signed out
 * must not hear that account's messages.
 */
class PhoneReach(
    private val sync: Sync,
    private val line: MessageLine,
    /** Kept until it got through, so signing out works without a connection too. */
    private val unsaid: Secret<Goodbye>,
    private val appId: String,
    private val isTest: Boolean,
) {
    private var address: String? = null
    /** The account that heard the address since the app opened. */
    private var knownBy: String? = null
    private val oneAtATime = Mutex()

    init {
        sync.leaving = ::leave
    }

    /** Asked for at every opening, because an address can change or be forgotten. */
    suspend fun open() {
        if (sync.isOn) line.open()
        share()
    }

    suspend fun moveTo(address: String) {
        if (address != this.address) knownBy = null
        this.address = address
        share()
    }

    /** Tells the server what it doesn't know yet. When that fails, the next call tries again. */
    private suspend fun share() = oneAtATime.withLock {
        // First, or it would undo what comes after it.
        sayGoodbye()
        val address = address ?: return@withLock
        val trader = sync.user ?: return@withLock
        if (knownBy == trader) return@withLock
        sync.ask { server, session -> server.register(address, session) }
        // Either may have changed on the way.
        if (address == this.address && trader == sync.user) knownBy = trader
    }

    private suspend fun Server.register(address: String, session: Server.Session) {
        // An Android phone has one address, for messages and for rings.
        val phone = buildJsonObject {
            put("p_token", address)
            put("p_kind", "alert")
            put("p_platform", "android")
            put("p_app", appId)
            put("p_test", isTest)
        }
        ask("rest/v1/rpc/register_device", phone.toString(), session)
    }

    private suspend fun leave(session: Server.Session) {
        unsaid.save(Goodbye(session, address))
        address = null
        knownBy = null
        line.close()
        try {
            share()
        } catch (_: Server.Failure) {
            // The next opening says it.
        }
    }

    /** Throws when the server can't be reached, and then it stays unsaid. */
    private suspend fun sayGoodbye() {
        val goodbye = unsaid.read() ?: return
        val server = sync.server ?: return
        val session =
            try {
                forget(goodbye, server)
            } catch (away: Server.Failure.Unreachable) {
                throw away
            } catch (_: Server.Failure) {
                // The server won't hear it from this sign-in, now or later.
                goodbye.session
            }
        server.signOut(session)
        unsaid.save(null)
    }

    /** Returns the sign-in to end, which may have been renewed for this. */
    private suspend fun forget(goodbye: Goodbye, server: Server): Server.Session {
        val address = goodbye.address ?: return goodbye.session
        val isFresh = goodbye.session.until > System.currentTimeMillis() + 60_000
        val session = if (isFresh) goodbye.session else renew(goodbye, server)
        server.ask(
            "rest/v1/rpc/forget_device",
            buildJsonObject { put("p_token", address) }.toString(),
            session,
        )
        return session
    }

    /** A sign-in can be renewed only once, so the new one is kept before it is used. */
    private suspend fun renew(goodbye: Goodbye, server: Server): Server.Session {
        val session = server.refresh(goodbye.session)
        unsaid.save(goodbye.copy(session = session))
        return session
    }
}

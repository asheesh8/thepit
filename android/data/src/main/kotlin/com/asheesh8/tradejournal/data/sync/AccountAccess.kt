package com.asheesh8.tradejournal.data.sync

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.launch

/** Holds the sign-in, renews it, and asks the server with it. It knows nothing about the journal. */
internal class AccountAccess(
    private val server: Server?,
    private val secrets: Secrets,
    private val scope: CoroutineScope,
    /** The server won't take this sign-in any more, so the trader has to sign in again. */
    private val onRefused: () -> Unit,
) {
    var session: Server.Session? = null
        private set

    /** Goes up whenever the account changes hands, so an answer that was on its way is thrown out. */
    var accountSession = 0
        private set

    private var renewal: Deferred<Result<Server.Session>>? = null

    /** Picks up the sign-in from the last time the app was open. */
    fun restore() {
        session = secrets.read()
    }

    /** False when the phone couldn't keep the sign-in. Then nothing has changed. */
    fun begin(new: Server.Session): Boolean {
        if (!secrets.save(new)) return false
        accountSession++
        session = new
        return true
    }

    fun end() {
        accountSession++
        renewal = null
        session = null
        secrets.save(null)
    }

    /** Asks with a sign-in that is still good, and renews it once if the server says it isn't. */
    suspend fun <T> asking(ask: suspend (Server, Server.Session) -> T): T {
        val server = server ?: throw Server.Failure.Refused()
        var session = session ?: throw Server.Failure.Refused()
        if (session.until < System.currentTimeMillis() + 60_000) session = renew(server, session)
        return try {
            ask(server, session)
        } catch (_: Server.Failure.Refused) {
            ask(server, renew(server, session))
        }
    }

    /**
     * A sign-in can be renewed only once, so two askers share one renewal, and it finishes even if nobody waits for it.
     */
    private suspend fun renew(server: Server, old: Server.Session): Server.Session {
        renewal?.let {
            return it.await().getOrThrow()
        }
        val accountSession = accountSession
        val answer = CompletableDeferred<Result<Server.Session>>()
        renewal = answer
        scope.launch {
            val result =
                try {
                    val new = server.refresh(old)
                    if (accountSession == this@AccountAccess.accountSession) {
                        session = new
                        secrets.save(new)
                        Result.success(new)
                    } else Result.failure(AccountChanged())
                } catch (refused: Server.Failure.Refused) {
                    if (accountSession == this@AccountAccess.accountSession) onRefused()
                    Result.failure(refused)
                } catch (other: Throwable) {
                    Result.failure(other)
                }
            if (renewal === answer) renewal = null
            answer.complete(result)
        }
        return answer.await().getOrThrow()
    }
}

/** The account changed hands while an answer was on its way. */
internal class AccountChanged : Exception()

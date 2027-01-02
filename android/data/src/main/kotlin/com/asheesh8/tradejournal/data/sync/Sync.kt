package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.journal.writeWhole
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.data.strategies.findSharedStrategies
import com.asheesh8.tradejournal.data.strategies.findStrategiesSharedBy
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.Time
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.io.IOException
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable

/**
 * Keeps a copy of the journal in the trader's ThePit account. The phone always works without it: everything is written
 * here first, and sent when there is a connection. Everything here is called from one thread, the one [scope] runs on.
 */
class Sync(
    /** Null until ThePit's address is filled in. Nothing can be sent before that. */
    val server: Server?,
    private val file: File,
    secrets: Secrets,
    private val store: CheckInStore,
    private val ledger: Ledger,
    private val scope: CoroutineScope,
    /** A newer app may read what an older one couldn't, so it asks for everything once more. */
    private val build: String = "",
) {
    /** What this phone and the account last agreed on. */
    @Serializable
    data class Known(
        val user: String,
        val email: String,
        val rev: Int = 0,
        val items: Map<SyncedItems.Key, Seen> = emptyMap(),
        /** Sleep, mood and arguments are only sent when the trader says so. */
        val checkIns: Boolean = false,
        @Serializable(Time::class) val at: Instant? = null,
        val build: String = "",
    ) {
        internal val withoutCheckIns
            get() = copy(items = items.filterKeys { it.kind != SyncedItems.Kind.CheckIn })
    }

    @Serializable data class Seen(val rev: Int, val body: String? = null)

    enum class Trouble {
        Offline,
        SignedOut,
        Broken,
    }

    /** The other parts that keep their own things on the server. */
    var parts: List<SyncedPart> = emptyList()

    /** Takes over ending the sign-in, for whoever still has something to say with it. */
    var leaving: (suspend (Server.Session) -> Unit)? = null

    val website = Website(File(file.parentFile, "website.json"))
    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}
        set(value) {
            field = value
            website.changed = value
        }

    var known: Known? = null
        private set(value) {
            field = value
            changed()
        }

    private val access = AccountAccess(server, secrets, scope, onRefused = ::drop)
    private val session
        get() = access.session

    var busy = false
        private set(value) {
            field = value
            changed()
        }

    var trouble: Trouble? = null
        private set(value) {
            field = value
            changed()
        }

    private var waiting: Job? = null
    /** Someone asked for another look while one was running. */
    private var again = false

    val isOn
        get() = session != null && known != null

    /** Who is signed in. */
    val user
        get() = session?.user

    init {
        if (server != null) {
            var was =
                try {
                    json.decodeFromString(Known.serializer(), file.readText())
                } catch (_: IOException) {
                    null
                } catch (_: IllegalArgumentException) {
                    null
                }
            // A phone that was emptied or restored can still hold an old sign-in.
            if (was == null) access.end() else access.restore()
            if (was != null) {
                if (session == null) trouble = Trouble.SignedOut
                // A book that couldn't be read is not a book the trader emptied. Fetch it again, delete nothing.
                if (ledger.hasNoReadableBook) was = was.copy(items = emptyMap(), rev = 0)
                if (was.checkIns && store.signed.isEmpty()) was = was.withoutCheckIns.copy(rev = 0)
                if (was.build != build) was = was.copy(rev = 0, build = build)
            }
            known = was
        }
    }

    // Signing in and out

    /** With an email or a username. */
    suspend fun signIn(name: String, password: String): SignInProblem? {
        val server = server ?: return SignInProblem.Broken
        return oneAtATime {
            try {
                begin(server, if ('@' in name) server.signIn(name, password) else server.signInAs(name, password))
            } catch (failure: Server.Failure) {
                explain(failure)
            }
        }
    }

    suspend fun isTaken(username: String): SignInProblem? =
        try {
            if (server?.isTaken(username) == true) SignInProblem.Taken else null
        } catch (failure: Server.Failure) {
            explain(failure)
        }

    suspend fun signUp(username: String, email: String, password: String): SignUp {
        val server = server ?: return SignUp.Failed(SignInProblem.Broken)
        // Asked first, so no account is made that this phone then couldn't use.
        known?.let {
            return SignUp.Failed(SignInProblem.SomeoneElse(it.email))
        }
        return oneAtATime {
            try {
                val new = server.signUp(username, email, password)
                if (new == null) SignUp.CheckEmail else begin(server, new)?.let { SignUp.Failed(it) } ?: SignUp.SignedIn
            } catch (failure: Server.Failure) {
                SignUp.Failed(explain(failure))
            }
        }
    }

    /** Says the same whether or not anyone has that email. */
    suspend fun forgot(email: String): SignInProblem? =
        try {
            server?.forgot(email)
            null
        } catch (failure: Server.Failure) {
            explain(failure)
        }

    private suspend fun begin(server: Server, new: Server.Session): SignInProblem? {
        known?.let {
            if (it.user != new.user) {
                server.signOut(new)
                return SignInProblem.SomeoneElse(it.email)
            }
        }
        if (!access.begin(new)) {
            server.signOut(new)
            return SignInProblem.Broken
        }
        trouble = null
        keep((known ?: Known(new.user, new.email, build = build)).copy(email = new.email))
        soon(0)
        return null
    }

    /** The journal stays on this phone, and the copy stays in the account. */
    suspend fun signOut() {
        val old = session
        drop()
        if (old != null) leave(old)
    }

    /** Ends a sign-in on the server too. */
    private suspend fun leave(old: Server.Session) {
        leaving?.invoke(old) ?: server?.signOut(old)
    }

    private fun drop() {
        waiting?.cancel()
        access.end()
        trouble = if (known == null) null else Trouble.SignedOut
    }

    /**
     * Empties the account's copy, then signs out. False when the server couldn't be reached, and then nothing has
     * changed.
     */
    suspend fun erase(): Boolean {
        // Something on its way must not land after the account was emptied.
        waiting?.cancel()
        return oneAtATime {
            if (session != null) {
                try {
                    val trader = trader()
                    for (part in parts) part.erase(trader)
                    access.asking { server, session -> server.erase(session) }
                } catch (_: Server.Failure) {
                    return@oneAtATime false
                } catch (_: AccountChanged) {
                    return@oneAtATime false
                }
                signOut()
            }
            for (part in parts) part.forget(phoneToo = true)
            forgetOwner()
            true
        }
    }

    /** Deletes the account itself, and everything in it on the website. What is on this phone stays. */
    suspend fun deleteAccount(): Boolean {
        waiting?.cancel()
        return oneAtATime {
            if (session == null) return@oneAtATime false
            try {
                access.asking { server, session -> server.deleteAccount(session) }
            } catch (_: Server.Failure) {
                return@oneAtATime false
            } catch (_: AccountChanged) {
                return@oneAtATime false
            }
            for (part in parts) part.forget(phoneToo = false)
            signOut()
            forgetOwner()
            true
        }
    }

    private fun forgetOwner() {
        file.delete()
        website.forget()
        known = null
        trouble = null
    }

    /** Turning check-ins off also takes them out of the account. False when that didn't happen. */
    suspend fun send(checkIns: Boolean): Boolean = oneAtATime {
        if (known == null || known?.checkIns == checkIns) return@oneAtATime false
        if (!checkIns)
            try {
                access.asking { server, session -> server.forget(SyncedItems.Kind.CheckIn, session) }
            } catch (_: Server.Failure) {
                return@oneAtATime false
            } catch (_: AccountChanged) {
                return@oneAtATime false
            }
        val now = known ?: return@oneAtATime false
        keep(now.withoutCheckIns.copy(checkIns = checkIns, rev = if (checkIns) 0 else now.rev))
        soon(0)
        true
    }

    // Keeping up

    /** Something was written. Waits a moment, so a few quick changes go together. */
    fun soon(after: Long = 2000) {
        if (!isOn) return
        waiting?.cancel()
        // Only the wait can be called off. Once it is asking, it finishes.
        waiting =
            scope
                .launch(start = CoroutineStart.LAZY) {
                    delay(after)
                    waiting = null
                    now()
                }
                .also { it.start() }
    }

    /**
     * Sends what changed here and takes what changed elsewhere, until both sides agree. [everything] also brings the
     * website's side down again, however recently that was done.
     */
    suspend fun now(everything: Boolean = false) {
        if (!isOn) return
        if (busy) {
            again = true
            return
        }
        again = false
        oneAtATime {
            try {
                val late = syncParts()
                syncUntilSettled()
                // After the journal, so an account that is in both keeps what the phone knows about it.
                val accounts =
                    known
                        ?.items
                        ?.keys
                        .orEmpty()
                        .filter { it.kind == SyncedItems.Kind.Account }
                        .mapTo(HashSet()) { it.key }
                val accountSession = access.accountSession
                website.fetch(known?.user ?: throw AccountChanged(), ledger, accounts, everything) { path ->
                    access
                        .asking { server, session -> server.ask(path, null, session, "GET") }
                        .also { if (accountSession != access.accountSession) throw AccountChanged() }
                }
                if (changes().isNotEmpty()) syncUntilSettled()
                late?.let { throw it }
                trouble = null
            } catch (_: Server.Failure.Refused) {
                trouble = Trouble.SignedOut
            } catch (_: Server.Failure.Unreachable) {
                trouble = Trouble.Offline
            } catch (_: Server.Failure) {
                trouble = Trouble.Broken
            } catch (_: AccountChanged) {}
        }
        if (again) {
            again = false
            soon(0)
        }
    }

    /** A part that fails doesn't hold up the journal, so its failure is handed back for later. */
    private suspend fun syncParts(): Server.Failure? {
        val trader = trader()
        var late: Server.Failure? = null
        for (part in parts) {
            try {
                part.sync(trader)
            } catch (refused: Server.Failure.Refused) {
                throw refused
            } catch (failure: Server.Failure) {
                late = failure
            }
        }
        return late
    }

    /** Asks as whoever is signed in now. Once someone else is, every answer is thrown out. */
    private fun trader(): Trader {
        val accountSession = access.accountSession
        return Trader(known?.user ?: throw AccountChanged()) { request ->
            val answer = access.asking { server, session ->
                if (accountSession != access.accountSession) throw AccountChanged()
                server.ask(request.path, request.body, session, request.method, request.prefer)
            }
            if (accountSession != access.accountSession) throw AccountChanged()
            answer
        }
    }

    /** One thing at a time with the account. */
    private suspend fun <T> oneAtATime(what: suspend () -> T): T {
        while (busy) delay(20)
        busy = true
        try {
            return what()
        } finally {
            busy = false
        }
    }

    private suspend fun syncUntilSettled() {
        repeat(50) {
            exchange(changes().take(500))
            if (changes().isEmpty()) return
        }
    }

    private val kinds
        get() = SyncedItems.Kind.entries.filter { it != SyncedItems.Kind.CheckIn || known?.checkIns == true }

    /** What is here now. A long journal takes a moment to read out, so that happens off to the side. */
    private suspend fun here(): Map<SyncedItems.Key, String> {
        while (true) {
            val signed = if (known?.checkIns == true) store.signed else null
            val book = ledger.book
            val items = withContext(Dispatchers.Default) { SyncedItems(signed, book).items }
            // Something may have been written in the meantime.
            if (book === ledger.book && (signed == null || signed === store.signed)) return items
        }
    }

    private suspend fun changes(): List<Server.Change> {
        val here = here()
        val there = known?.items ?: return emptyList()
        return (here.keys + there.keys)
            // No screen deletes a single check-in, so a missing one was lost, not deleted.
            .filter { here[it] != there[it]?.body && !(it.kind == SyncedItems.Kind.CheckIn && here[it] == null) }
            .sortedWith(compareBy({ it.kind }, { it.key }))
            .map { Server.Change(it, there[it]?.rev, here[it]) }
    }

    private suspend fun exchange(changes: List<Server.Change>) {
        val accountSession = access.accountSession
        val since = known?.rev ?: return
        val reply = access.asking { server, session -> server.sync(since, changes, kinds, session) }
        val here = here()
        // From here to the end nothing else gets a word in.
        val before = known
        if (accountSession != access.accountSession || before == null) throw AccountChanged()

        val sent = changes.associate { it.key to it.body }
        val day = TradingDay.at()
        val items = before.items.toMutableMap()
        val taken = mutableMapOf<SyncedItems.Key, String?>()
        for (row in reply.items) {
            val mine = here[row.key]
            val agreed = items[row.key]?.body
            items[row.key] = Seen(row.rev, row.body)
            if (row.unreadable || mine == row.body || row.key in sent && sent[row.key] == row.body) continue
            val result = if (mine == agreed) row.body else SyncedItems.settle(row.key.kind, mine, row.body, day)
            if (result != mine) taken[row.key] = result
        }
        if (taken.isNotEmpty()) {
            makeRoom(taken)
            ledger.apply(taken)
            store.apply(taken)
            // Not written down yet, so it is not agreed yet either.
            if (ledger.saveFailed || store.saveFailed) throw Server.Failure.NotSaved()
        }
        keep(before.copy(rev = maxOf(before.rev, reply.rev), items = items, at = Clock.now))
    }

    /** Accounts go by their names. One made here with the same name as one that is arriving becomes "#2". */
    private fun makeRoom(taken: Map<SyncedItems.Key, String?>) {
        for ((key, text) in taken) {
            if (
                key.kind != SyncedItems.Kind.Account ||
                    text == null ||
                    ledger.book.accounts.any { it.id.equals(key.key, true) }
            )
                continue
            val name = SyncedItems.read(PropAccount.serializer(), text)?.name ?: continue
            val old = ledger.accountNamed(name) ?: continue
            val free = generateSequence(2) { it + 1 }.map { "$name #$it" }.first { ledger.accountNamed(it) == null }
            ledger.renameAccount(old.id, free)
            store.rename(name, free)
        }
    }

    /** What other traders share. Null when it couldn't be reached. */
    suspend fun findSharedStrategies(id: String? = null) = readShared { findSharedStrategies(it, id) }

    /** What one trader shares. Null when it couldn't be reached. */
    suspend fun findStrategiesSharedBy(owner: String) = readShared { findStrategiesSharedBy(it, owner) }

    private suspend fun readShared(read: suspend (Trader) -> List<SharedStrategy>): List<SharedStrategy>? =
        try {
            if (isOn) read(trader()) else null
        } catch (_: Server.Failure) {
            null
        } catch (_: AccountChanged) {
            null
        }

    /** For the other parts of the app that talk to the server. */
    internal suspend fun <T> ask(what: suspend (Server, Server.Session) -> T): T =
        try {
            access.asking(what)
        } catch (_: AccountChanged) {
            throw Server.Failure.Refused()
        }

    /** What the live line shows to be let in. */
    suspend fun findAccess(): String = ask { _, session -> session.access }

    private suspend fun keep(next: Known) {
        known = next
        // If this can't be written, the next launch asks again from the last place. Nothing is lost.
        withContext(NonCancellable + Dispatchers.IO) {
            try {
                writeWhole(file, json.encodeToString(Known.serializer(), next).toByteArray())
            } catch (_: IOException) {}
        }
    }
}

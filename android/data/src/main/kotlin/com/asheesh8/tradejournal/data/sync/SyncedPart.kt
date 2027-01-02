package com.asheesh8.tradejournal.data.sync

/** Who is signed in, and a way to ask the server as them. */
class Trader(val id: String, private val send: suspend (Request) -> String) {
    class Request(val path: String, val method: String, val body: String?, val prefer: String?)

    suspend fun ask(path: String, method: String = "GET", body: String? = null, prefer: String? = null) =
        send(Request(path, method, body, prefer))
}

/** A part of the app with its own file and its own place on the server. [Sync] tells it when to keep up. */
interface SyncedPart {
    /** Brings this phone and the account to the same. */
    suspend fun sync(trader: Trader)

    /** Takes what this phone wrote out of the account. */
    suspend fun erase(trader: Trader)

    /** The account is no longer this phone's. With [phoneToo], everything here goes as well. */
    fun forget(phoneToo: Boolean)
}

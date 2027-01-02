package com.asheesh8.tradejournal.data.calls

/**
 * The connection to one other person in a call. The real one speaks WebRTC; tests use a pretend one. Everything that
 * suspends can throw [CallPeer.Confused].
 */
interface CallPeer {
    enum class State {
        Connecting,
        Connected,
        Lost,
        Closed,
    }

    /** What a connection reports by itself. */
    sealed interface News

    data object WantsOffer : News

    data class FoundCandidate(val candidate: CallCandidate) : News

    data class Changed(val state: State) : News

    /** The other side's words made no sense to this connection. */
    class Confused(why: String) : Exception(why)

    /** No offer is waiting for an answer. */
    val isSettled: Boolean
    val state: State

    suspend fun makeOffer(): CallSession

    suspend fun makeAnswer(): CallSession

    /** Takes the other side's words, dropping an offer of our own that is still open. */
    suspend fun take(session: CallSession)

    suspend fun add(candidate: CallCandidate)

    /** Puts my voice, and my camera if it's on, into the connection. */
    fun bringMine()

    fun restart()

    fun close()
}

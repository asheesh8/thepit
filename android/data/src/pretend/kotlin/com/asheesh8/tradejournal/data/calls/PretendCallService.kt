package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.sync.Server

/** What the server would answer about calls. [me] is who asks. */
open class PretendCallService(private val me: String) : CallService {
    var rooms = emptyList<CallRoom>()
    var blocked = emptySet<String>()
    var strangers = emptySet<String>()
    var isDown = false
    var sharedNotes = ""
    var said = emptyList<String>()
        private set

    /** Someone with the app open is rung. */
    var onRing: suspend (person: String, room: CallRoom) -> Unit = { _, _ -> }

    private fun <T> answer(value: T): T {
        if (isDown) throw Server.Failure.Unreachable()
        return value
    }

    override suspend fun findRoom(id: String) = answer(rooms.find { it.id == id })

    override suspend fun doWeFollowEachOther(person: String) = answer(person !in strangers)

    override suspend fun findBlocked() = answer(blocked)

    override suspend fun findRoutes() = answer(CallRoute.free)

    override suspend fun ring(person: String, room: CallRoom) = answer(onRing(person, room))

    override suspend fun announce(room: CallRoom) {
        said = answer(said + CallWords.startedBy(me))
    }

    override suspend fun sendNotes(notes: String, room: CallRoom) {
        said = answer(said + CallWords.fromNotes(notes))
    }

    override suspend fun loadSharedNotes(room: String) = answer(sharedNotes)

    override suspend fun saveSharedNotes(new: String, old: String, room: String): String? {
        if (answer(sharedNotes) != old) return sharedNotes
        sharedNotes = new
        return null
    }
}

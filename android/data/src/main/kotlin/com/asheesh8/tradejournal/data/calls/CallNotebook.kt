package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.sync.Server

/** What I write down during calls. Only I see it until I send it. */
class CallNotebook(private val service: CallService, private val changed: () -> Unit) {
    /** What I'm writing during the call that goes on now. */
    var words = ""
        set(value) {
            field = value.take(LONGEST)
            changed()
        }

    /** Notes from calls that are over, oldest first. */
    var waiting = emptyList<CallNotes>()
        private set

    var isSending = false
        private set

    /** The last try to send them didn't work. */
    var hasFailed = false
        private set

    /** The call is over. */
    internal fun keep(room: CallRoom, seconds: Long?) {
        if (words.isNotBlank()) waiting = waiting + CallNotes(room, words.trim(), seconds)
        words = ""
    }

    /** Puts them in the chat, or keeps them here when that doesn't work. */
    suspend fun send(notes: CallNotes) {
        if (isSending) return
        isSending = true
        changed()
        try {
            service.sendNotes(notes.words, notes.room)
            throwAway(notes)
        } catch (_: Server.Failure) {
            hasFailed = true
        } finally {
            isSending = false
            changed()
        }
    }

    fun throwAway(notes: CallNotes) {
        waiting = waiting.filter { it.id != notes.id }
        hasFailed = false
        changed()
    }

    /** Someone else signed in. */
    internal fun forget() {
        words = ""
        waiting = emptyList()
        hasFailed = false
        changed()
    }

    private companion object {
        /** A chat message holds 2,000 letters, and the heading needs some of them. */
        const val LONGEST = 1900
    }
}

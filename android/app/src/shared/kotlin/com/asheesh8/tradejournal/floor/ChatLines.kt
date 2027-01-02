package com.asheesh8.tradejournal.floor

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Clock
import java.util.UUID
import kotlinx.coroutines.CancellationException

/** What was written in one chat, and what is on its way. */
internal class ChatLines(private val pit: Pit, private val id: String) {
    private val floor = pit.floor

    /** Null until the first answer. */
    var lines by mutableStateOf<List<Sent>?>(null)
        private set

    /** One of us stopped following the other. What was said can still be read. */
    var isClosed by mutableStateOf(false)
        private set

    private val chat
        get() = floor.chats?.firstOrNull { it.id == id }

    /** Asks for what came after the last line. */
    suspend fun load() {
        // Said once, not every three seconds.
        if (lines == null) {
            if (!floor.attempt(::fetch)) lines = emptyList()
        } else unlessItFails(::fetch)
    }

    private suspend fun fetch() {
        val since = lines?.lastOrNull { it.state == Sent.State.Done }?.message?.at
        val new = floor.service?.messages(id, since) ?: return
        take(new)
        new.lastOrNull()?.let { floor.saw(it, id) }
    }

    private fun take(new: List<FloorMessage>) {
        var all = lines.orEmpty()
        for (message in new) {
            if (all.any { it.message.id == message.id }) continue
            // It was sent from here, and this answer came first.
            val sending = all.firstOrNull {
                it.state == Sent.State.Sending && it.message.by == message.by && it.message.body == message.body
            }
            all =
                if (sending == null) all + Sent(message.id, message)
                else all.map { if (it === sending) it.copy(message = message, state = Sent.State.Done) else it }
        }
        lines = all
    }

    /** Whether the other person and I may still write to each other. */
    suspend fun checkIfClosed(chat: FloorChat) {
        val other = chat.takeIf { !it.group }?.people?.firstOrNull() ?: return
        unlessItFails { floor.service?.person(other.id)?.let { isClosed = !it.canWrite } }
    }

    fun send(words: String, me: FloorMe) {
        val message = FloorMessage(UUID.randomUUID().toString(), me.id, me.name, words, Clock.now)
        val line = Sent(UUID.randomUUID().toString(), message, Sent.State.Sending)
        lines = lines.orEmpty() + line
        deliver(line)
    }

    fun sendAgain(line: Sent) {
        change(line.key) { it.copy(state = Sent.State.Sending) }
        deliver(line)
    }

    private fun deliver(line: Sent) = pit.work {
        var sent: FloorMessage? = null
        floor.attempt {
            try {
                sent = floor.service?.send(line.message.body, id)
            } catch (refused: Server.Failure.Refused) {
                if (chat?.group == false) isClosed = true else throw refused
            }
        }
        val done = sent
        if (done == null) {
            change(line.key) { if (it.state == Sent.State.Sending) it.copy(state = Sent.State.Failed) else it }
            return@work
        }
        // The next look at the chat may have brought it already.
        val isHere = lines.orEmpty().any { it.key != line.key && it.message.id == done.id }
        change(line.key) { it.copy(state = Sent.State.Done, message = if (isHere) it.message else done) }
        floor.saw(done, id)
    }

    private fun change(key: String, edit: (Sent) -> Sent) {
        lines = lines?.map { if (it.key == key) edit(it) else it }
    }
}

/** For what is asked again soon, or isn't worth a word. */
private suspend fun unlessItFails(ask: suspend () -> Unit) {
    try {
        ask()
    } catch (stopped: CancellationException) {
        throw stopped
    } catch (_: Exception) {}
}

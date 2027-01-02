package com.asheesh8.tradejournal.calls

import com.asheesh8.tradejournal.data.calls.CallPatience
import com.asheesh8.tradejournal.data.calls.CallRoom
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.calls.LiveLine
import com.asheesh8.tradejournal.data.calls.PretendBell
import com.asheesh8.tradejournal.data.calls.PretendCallService
import com.asheesh8.tradejournal.data.calls.PretendCallTools
import com.asheesh8.tradejournal.data.calls.PretendExchange
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.floor.PretendFloor
import com.asheesh8.tradejournal.floor.PretendShownMedia
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Calls with the made-up people on the Floor. Each of them has a real [Calls] of their own, and all of them meet on an
 * exchange inside this phone. There is no sound.
 *
 * Samples can ask for "-ringing", "-talking" or "-group", with "-chart" and "-camera" for something to see. With
 * "-silent" nobody ever answers.
 */
class PretendCalls(
    private val floor: PretendFloor,
    private val scope: CoroutineScope,
    private val arguments: List<String> = emptyList(),
) {
    private val exchange = PretendExchange()
    private val others = mutableMapOf<String, Calls>()
    private val answersAfter = if ("-talking" in arguments) 0L else 2_000L
    val mine = makeCalls(floor.myId)

    private fun makeCalls(person: String): Calls {
        val server = Server("https://example.invalid", "") { Server.Answer(200, "{}") }
        val line = LiveLine(server, scope, dial = { exchange.dial() }) { "token" }
        val tools = PretendCallTools(scope, PretendBell(canRing = false)) { makeMedia(person) }
        val patience = if ("-silent" in arguments) CallPatience(waitingForAnswer = 1_500) else CallPatience()
        return Calls(Service(person), line, tools, scope, patience) { person }
    }

    private fun makeMedia(person: String) =
        PretendShownMedia(
            scope,
            theyShowScreen = "-chart" in arguments && person == floor.myId,
            theyShowCamera = "-group" in arguments && "-camera" in arguments && person == floor.myId,
        )

    private inner class Service(private val person: String) : PretendCallService(floor.myName) {
        override suspend fun findRoom(id: String): CallRoom? {
            val chat = floor.chats().find { it.id == id } ?: return null
            if (person == floor.myId) return CallRoom(chat)
            val me = FloorChat.Who(floor.myId, floor.myName, null)
            val name = if (chat.group) chat.name else me.name
            return CallRoom(chat.id, name, chat.group, chat.people.filter { it.id != person } + me)
        }

        override suspend fun ring(person: String, room: CallRoom) {
            scope.launch { pickUp(person, room) }
        }

        override suspend fun announce(room: CallRoom) {
            super.announce(room)
            if (person == floor.myId) floor.writeFromCall(said.last(), room.id)
        }

        override suspend fun sendNotes(notes: String, room: CallRoom) {
            super.sendNotes(notes, room)
            floor.writeFromCall(said.last(), room.id)
        }

        override suspend fun loadSharedNotes(room: String) = sharedNotes.ifEmpty { NOTES }.also { sharedNotes = it }
    }

    private fun callsOf(person: String) = others.getOrPut(person) { makeCalls(person) }

    private suspend fun pickUp(person: String, room: CallRoom) {
        val theirs = callsOf(person)
        if ("-silent" in arguments) return
        theirs.hearInvitation(room.id)
        delay(answersAfter)
        theirs.answer()
    }

    /** Starts the call that the sample asks for. */
    fun play() {
        scope.launch {
            val service = mine.service
            when {
                "-ringing" in arguments -> ringMe()
                "-group" in arguments -> joinGroup()
                "-talking" in arguments -> mine.start(service.findRoom(PretendFloor.MESSAGE_ROOM)!!)
            }
            if ("-camera" in arguments) mine.useCamera(true)
        }
    }

    private suspend fun ringMe() {
        val caller = mine.service.findRoom(PretendFloor.MESSAGE_ROOM)!!.other!!.id
        scope.launch {
            callsOf(caller).run { start(service.findRoom(PretendFloor.MESSAGE_ROOM)!!) }
        }
        mine.hearInvitation(PretendFloor.MESSAGE_ROOM)
    }

    private suspend fun joinGroup() {
        val group = floor.chats().first { it.group }
        for (person in group.people) callsOf(person.id).run { start(service.findRoom(group.id)!!) }
        mine.start(CallRoom(group))
    }

    private companion object {
        const val NOTES = "Friday. Nobody trades the first five minutes.\n\nAsia low 21,140. London high 21,262."
    }
}

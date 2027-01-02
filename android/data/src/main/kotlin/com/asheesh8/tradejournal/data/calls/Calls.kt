package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Clock
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** How long each part of a call may take, in milliseconds. */
data class CallPatience(
    val ringing: Long = 30_000,
    val waitingForAnswer: Long = 40_000,
    val connecting: Long = 20_000,
    /** How long the page says why a call ended. */
    val reading: Long = 3_000,
)

/**
 * The call the trader is in, if there is one. Only one at a time. Everything here is called from one thread, the one
 * [scope] runs on.
 */
class Calls(
    /** What the server knows about calls. */
    val service: CallService,
    private val live: LiveLine,
    private val tools: CallTools,
    private val scope: CoroutineScope,
    private val patience: CallPatience = CallPatience(),
    /** Who is signed in. */
    private val findMe: () -> String?,
) {
    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}
    var call: Call? = null
        private set(value) {
            field = value
            changed()
        }

    /** Everyone in the call, by id, and me among them. */
    var people = emptySet<String>()
        private set(value) {
            field = value
            changed()
        }

    /** The call's page lies over the app. Otherwise a strip at the top says that it goes on. */
    var isOpen = false
        set(value) {
            field = value
            changed()
        }

    /** What went wrong without ending the call. */
    var problem: String? = null
        private set(value) {
            field = value
            changed()
        }

    /** The voices and pictures, while the call lasts. */
    var media: CallMedia? = null
        private set

    val notes = CallNotebook(service, ::hearNotebook)

    private val me
        get() = findMe()?.lowercase()

    /** Where I hear that someone is calling. */
    private var mine: LiveTopic? = null
    private var listeningAs: String? = null
    private var topic: LiveTopic? = null
    private var line: CallLine? = null
    /** People I blocked. In a group's call we don't see or hear each other. */
    private var shutOut = emptySet<String>()
    /** The stream my screen is in, while I show it. */
    private var myScreen: String? = null
    private var deadline: Job? = null
    private var lastInvitation: Invitation? = null

    private data class Invitation(val room: String, val at: Instant)

    /** Once the last notes are dealt with, nothing is left to show. */
    private fun hearNotebook() {
        if (call == null && notes.waiting.isEmpty()) isOpen = false else changed()
    }

    // Being reachable

    /** Listens for calls while signed in. Called when the app opens, and when the account changes. */
    fun listen() {
        val me = me
        if (me == listeningAs) return live.check()
        mine?.let(live::leave)
        mine = null
        if (listeningAs != null) leaveAccount()
        listeningAs = me
        if (me == null) return
        mine =
            live.join("user-calls-$me").also { topic ->
                topic.onEvent = { event, payload ->
                    val room = payload.text("roomId")
                    if (event == "call-invite" && room != null) scope.launch { hearInvitation(room) }
                }
            }
    }

    /** A call and its notes belong to the account that made them. */
    private fun leaveAccount() {
        end(why = null, Call.Ending.HungUp)
        call = null
        notes.forget()
    }

    /**
     * Someone is calling. This can come twice, over the live line and through Google, and then the second one is late.
     */
    suspend fun hearInvitation(room: String) {
        val now = Clock.now
        val last = lastInvitation
        val isRepeated = last != null && last.room.equals(room, true) && now < last.at + REPEATS
        if (isRepeated || isBusy) return
        lastInvitation = Invitation(room, now)
        // Whatever the invitation says, the room itself says who it is.
        val found =
            try {
                service.findRoom(room)
            } catch (_: Server.Failure) {
                null
            }
        if (found == null || found.isGroup || isBusy) return
        ring(found)
    }

    private val isBusy
        get() = call?.hasEnded == false

    private fun ring(room: CallRoom) {
        clear()
        val new = Call(room, Call.Incoming, isMine = false)
        call = new
        // Most phones ring by themselves, whatever the trader is doing. Then a strip is enough here.
        isOpen = !tools.bell.canRing
        tools.bell.show(new)
        watchCaller(new)
        endAfter(patience.ringing, new, Call.Incoming, "Missed a call from ${room.name}.", Call.Ending.Missed)
    }

    /** Listening in shows when the caller gives up, or when I answered on something else. */
    private fun watchCaller(new: Call) {
        val caller = new.room.other?.id?.lowercase()
        var wasThere = false
        val topic = live.join(new.room.topic)
        this.topic = topic
        topic.onPeople = { people ->
            val isThere = caller in people
            when {
                call?.stage != Call.Incoming -> {}
                me in people -> end("Answered somewhere else.", Call.Ending.AnsweredElsewhere)
                isThere -> wasThere = true
                wasThere -> end("Missed a call from ${new.room.name}.", Call.Ending.Missed)
            }
        }
    }

    // Calling

    suspend fun start(room: CallRoom) {
        isOpen = true
        if (isBusy) return
        clear()
        val stage = if (room.isGroup) Call.Joining else Call.Ringing
        val new = Call(room, stage, isMine = true)
        call = new
        val other = room.other
        if (other != null && !mayCall(other.id)) {
            if (isStill(new)) fail("${room.name} and I have to follow each other before we can call.")
            return
        }
        if (!isStill(new) || !enter(new)) return
        tools.bell.show(new)
        if (!room.isGroup) media?.playRingback(true)
        if (!tellOthers(new)) return
        if (!room.isGroup) endAfter(patience.waitingForAnswer, new, Call.Ringing, NO_ANSWER, Call.Ending.NoAnswer)
    }

    /** When the server can't say, the call is tried: the server itself won't let a stranger ring. */
    private suspend fun mayCall(person: String) =
        try {
            service.doWeFollowEachOther(person)
        } catch (_: Server.Failure) {
            true
        }

    /** False when nobody could be told, and then the call is over. */
    private suspend fun tellOthers(new: Call): Boolean {
        val other = new.room.other
        // A group that is already talking doesn't need telling.
        if (new.room.isGroup) {
            val here = topic?.findPeople().orEmpty()
            if (!isStill(new)) return false
            if ((here - me).isNotEmpty()) return true
        }
        try {
            if (other != null) tryToRing(other.id, new.room)
            service.announce(new.room)
            return true
        } catch (_: Server.Failure) {
            // Somebody is here already, so it doesn't matter that the message didn't go out.
            if (people.size < 2 && isStill(new)) fail("Couldn’t reach the other side. Is there a connection?")
            return isStill(new)
        }
    }

    /** Only reaches someone who has the app or the website open. The chat's message rings the rest. */
    private suspend fun tryToRing(person: String, room: CallRoom) {
        try {
            service.ring(person, room)
        } catch (_: Server.Failure) {
            // The message in the chat still goes out.
        }
    }

    suspend fun answer() {
        val answered = call?.takeIf { it.stage == Call.Incoming }?.copy(stage = Call.Joining) ?: return
        deadline?.cancel()
        call = answered
        isOpen = true
        tools.bell.show(answered)
        if (!enter(answered)) return
        endAfter(patience.connecting, answered, Call.Joining, "The call didn’t connect.", Call.Ending.Failed)
    }

    /** Not now. The caller is told, if they're still there. */
    fun decline() {
        if (call?.stage != Call.Incoming) return
        val me = me
        val topic = topic
        if (me != null && topic != null) live.tell(topic, "declined", buildJsonObject { put("from", me) })
        end(why = null, Call.Ending.HungUp)
    }

    fun hangUp() = end(why = null, Call.Ending.HungUp)

    /** Puts away the page that says how a call ended. */
    fun dismiss() {
        if (call?.hasEnded != true) return
        deadline?.cancel()
        putAway()
    }

    /** What I wrote during the call still waits to be sent or thrown away. */
    private fun putAway() {
        call = null
        isOpen = notes.waiting.isNotEmpty()
    }

    /** The same call is still going on, whatever happened to it in the meantime. */
    private fun isStill(other: Call) = call?.id == other.id && call?.hasEnded == false

    // Coming in

    /** Opens the microphone and the line to everyone in the room. False when the call ended. */
    private suspend fun enter(new: Call): Boolean {
        val me = me ?: return false.also { end(why = null, Call.Ending.Failed) }
        if (!tools.mayUseMicrophone()) {
            if (isStill(new)) fail("A call needs the microphone. I can allow it in the phone’s settings.")
            return false
        }
        if (new.room.isGroup && !findShutOut(new)) return false
        val routes = findRoutes()
        if (!isStill(new)) return false
        val media = tools.openMedia(routes)
        this.media = media
        connect(new, me, media)
        return true
    }

    /** Without knowing this, a group's call could connect me to someone I blocked. */
    private suspend fun findShutOut(new: Call): Boolean {
        try {
            shutOut = service.findBlocked().mapTo(mutableSetOf()) { it.lowercase() }
        } catch (_: Server.Failure) {
            if (isStill(new)) fail("Couldn’t reach the server. Is there a connection?")
            return false
        }
        return isStill(new)
    }

    private suspend fun findRoutes() =
        try {
            service.findRoutes()
        } catch (_: Server.Failure) {
            CallRoute.free
        }

    private fun connect(new: Call, me: String, media: CallMedia) {
        val topic = topic ?: live.join(new.room.topic).also { topic = it }
        val send = { signal: CallSignal -> live.tell(topic, SIGNAL, signal.toJson()) }
        val line = CallLine(me, scope, send, media::makePeer)
        this.line = line
        line.shutOut(shutOut)
        line.onState = ::hearState
        line.onScreen = media::markScreen
        line.onLeft = { person ->
            media.forget(person)
            hearGone(person)
        }
        topic.onEvent = { event, payload -> hearEvent(event, payload, line) }
        topic.onPeople = { hearPeople(it, line) }
        topic.onRefused = { fail("This call isn’t open to me.") }
        comeIn(topic, me, line)
    }

    private fun comeIn(topic: LiveTopic, me: String, line: CallLine) {
        var hasEntered = topic.isJoined
        topic.onJoined = {
            // After a lost connection the others only need to know that I'm still here.
            if (hasEntered) live.tell(topic, SIGNAL, CallSignal(me, null, CallSignal.Ready).toJson()) else line.enter()
            hasEntered = true
        }
        if (topic.isJoined) line.enter()
        live.appear(me, topic)
        hearPeople(topic.people, line)
    }

    // What happens during the call

    private fun hearEvent(event: String, payload: JsonObject, line: CallLine) {
        when (event) {
            SIGNAL -> CallSignal.read(payload)?.let(line::hear)
            "declined" -> {
                val room = call?.room ?: return
                val isRinging = call?.stage == Call.Ringing && !room.isGroup
                if (isRinging) end("${room.name} can’t talk now.", Call.Ending.HungUpByThem)
            }
        }
    }

    private fun hearPeople(here: Set<String>, line: CallLine) {
        val now = here - shutOut
        val gone = people - now
        people = now
        line.see(now)
        // Someone can lose the live line for a moment, and the voices go on.
        for (person in gone) if (line.stateOf(person) != CallPeer.State.Connected) hearGone(person)
    }

    private fun hearState(person: String, state: CallPeer.State) {
        val now = call ?: return
        when (state) {
            CallPeer.State.Connected -> {
                deadline?.cancel()
                media?.playRingback(false)
                if (now.stage is Call.Talking) return
                change { it.copy(stage = Call.Talking(Clock.now)) }
            }
            CallPeer.State.Lost -> if (!now.room.isGroup) endUnlessBack(person, now)
            CallPeer.State.Connecting,
            CallPeer.State.Closed -> {}
        }
    }

    private fun endUnlessBack(person: String, lost: Call) {
        wait(patience.connecting) {
            val isBack = line?.stateOf(person) == CallPeer.State.Connected
            if (isStill(lost) && !isBack) fail("The connection was lost.")
        }
    }

    /** A direct call is over when the other person leaves. A group goes on. */
    private fun hearGone(person: String) {
        val now = call ?: return
        val isOther = now.room.other?.id.equals(person, ignoreCase = true)
        if (isOther && now.stage is Call.Talking) end("${now.room.name} hung up.", Call.Ending.HungUpByThem)
    }

    /** I just blocked someone. If we're in a call together, that ends here. */
    fun shutOut(person: String) {
        val id = person.lowercase()
        shutOut = shutOut + id
        if (call?.room?.other?.id?.lowercase() == id) return hangUp()
        line?.shutOut(setOf(id))
        people = people - id
    }

    fun mute(isMuted: Boolean) {
        media?.isMuted = isMuted
        change { it.copy(isMuted = isMuted) }
    }

    fun useLoudspeaker(isLoud: Boolean) {
        media?.isLoud = isLoud
        change { it.copy(isLoud = isLoud) }
    }

    suspend fun useCamera(isOn: Boolean) {
        problem = null
        if (isOn && !tools.mayUseCamera()) {
            problem = "I can allow the camera in the phone’s settings."
            return
        }
        val media = media ?: return
        if (!media.showCamera(isOn)) {
            problem = "The camera isn’t working right now."
            return
        }
        line?.bringMine()
        change { it.copy(isCameraOn = isOn) }
        // Nobody holds a phone to their ear on video.
        if (isOn) useLoudspeaker(true)
    }

    suspend fun showScreen() {
        problem = null
        if (!canShowScreen) return
        val asked = call
        val consent = tools.askForScreen() ?: return
        // Much may have happened while the phone asked.
        if (!canShowScreen || call?.id != asked?.id) return
        // The phone has to say that the screen is shown before it may be.
        change { it.copy(isShowingScreen = true) }
        val stream = media?.showScreen(consent, stopped = ::hideScreen)
        if (stream == null) {
            change { it.copy(isShowingScreen = false) }
            problem = "The screen can’t be shown right now."
            return
        }
        myScreen = stream
        line?.share(stream, isOn = true)
        line?.bringMine()
    }

    val canShowScreen
        get() = call?.let { it.stage is Call.Talking && !it.isShowingScreen } == true

    fun hideScreen() {
        val stream = myScreen ?: return
        myScreen = null
        media?.hideScreen()
        line?.share(stream, isOn = false)
        change { it.copy(isShowingScreen = false) }
    }

    private fun change(edit: (Call) -> Call) {
        val now = call?.takeIf { !it.hasEnded } ?: return
        call = edit(now).also(tools.bell::show)
    }

    // Ending

    private fun fail(why: String) = end(why, Call.Ending.Failed)

    /** Without a reason the page goes away at once. */
    private fun end(why: String?, how: Call.Ending) {
        val last = call?.takeIf { !it.hasEnded } ?: return
        val since = (last.stage as? Call.Talking)?.since
        notes.keep(last.room, since?.let { Duration.between(it, Clock.now).seconds })
        clear()
        tools.bell.end(last, how)
        if (why == null) return putAway()
        val ended = last.copy(stage = Call.Ended(why, how), isCameraOn = false, isShowingScreen = false)
        call = ended
        // I may want to call again or write, so that page waits for me.
        if (how != Call.Ending.NoAnswer) wait(patience.reading) { if (call?.id == ended.id) dismiss() }
    }

    private fun clear() {
        deadline?.cancel()
        line?.leave()
        line = null
        topic?.let(live::leave)
        topic = null
        myScreen = null
        media?.stop()
        media = null
        people = emptySet()
        shutOut = emptySet()
        problem = null
    }

    private fun endAfter(millis: Long, waiting: Call, stage: Call.Stage, why: String, how: Call.Ending) {
        // It may have moved on while the server was being asked.
        if (call?.id != waiting.id || call?.stage != stage) return
        wait(millis) { if (call?.id == waiting.id && call?.stage == stage) end(why, how) }
    }

    private fun wait(millis: Long, then: () -> Unit) {
        deadline?.cancel()
        deadline = scope.launch {
            delay(millis)
            then()
        }
    }

    private val CallRoom.topic
        get() = "call:${id.lowercase()}"

    private companion object {
        const val SIGNAL = "signal"
        const val NO_ANSWER = "No answer."
        /** Two invitations closer together than this are the same call. */
        val REPEATS: Duration = Duration.ofSeconds(5)
    }
}

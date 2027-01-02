package com.asheesh8.tradejournal.data.calls

import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.sync.Server
import java.util.concurrent.Executors
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking

/** Whole calls between made-up phones, with everything real except the sound and the server. */
class CallsTest {
    private val main = Executors.newSingleThreadExecutor().asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + main)
    private val exchange = PretendExchange()
    private val phones = mutableListOf<Phone>()

    private inner class Phone(val me: String, patience: CallPatience = QUICK) {
        val service = PretendCallService(me)
        val bell = PretendBell()
        val tools = PretendCallTools(scope, bell)
        private val server = Server("http://server", "key")
        private val live = LiveLine(server, scope, beatMillis = 200, dial = { exchange.dial() }) { "token" }
        val calls = Calls(service, live, tools, scope, patience) { me }

        init {
            phones += this
            service.onRing = { person, room ->
                val rung = phones.find { it.me == person }
                scope.launch { rung?.calls?.hearInvitation(room.id) }
            }
            calls.listen()
        }

        val stage
            get() = calls.call?.stage

        val isTalking
            get() = stage is Call.Talking

        val lastWords
            get() = (stage as? Call.Ended)?.why
    }

    private companion object {
        val QUICK = CallPatience(3000, 3000, 1500, 200)
        /** The page that says why it ended stays, so a test can read it. */
        val SLOW_READER = QUICK.copy(reading = 60_000)
    }

    @AfterTest
    fun stop() {
        scope.cancel()
        main.close()
    }

    private fun test(run: suspend () -> Unit) = runBlocking(main) { run() }

    private suspend fun waitUntil(what: String, isDone: () -> Boolean) {
        repeat(250) {
            if (isDone()) return
            delay(20)
        }
        assertTrue(isDone(), what)
    }

    private fun who(name: String) = FloorChat.Who(name, name)

    /** The same chat, as each of the two sees it. */
    private fun befriend(a: Phone, b: Phone) {
        a.service.rooms = listOf(CallRoom("room", b.me, people = listOf(who(b.me))))
        b.service.rooms = listOf(CallRoom("room", a.me, people = listOf(who(a.me))))
    }

    private suspend fun connect(caller: Phone, other: Phone) {
        caller.calls.start(caller.service.rooms.single())
        assertEquals(Call.Ringing, caller.stage)
        waitUntil("It never rang") { other.stage == Call.Incoming }
        other.calls.answer()
        waitUntil("They never talked") { caller.isTalking && other.isTalking }
    }

    @Test
    fun callingAnsweringAndHangingUp() = test {
        // Whoever's id comes first makes the offer, so both directions are worth a try.
        for ((caller, other) in listOf("ann" to "bo", "cy" to "abe")) {
            val one = Phone(caller, SLOW_READER)
            val two = Phone(other, SLOW_READER)
            befriend(one, two)
            connect(one, two)
            assertEquals(caller, two.bell.shown.first().room.name)
            one.calls.hangUp()
            assertNull(one.calls.call)
            waitUntil("Nobody noticed") { two.lastWords == "$caller hung up." }
            assertEquals(listOf(Call.Ending.HungUpByThem), two.bell.endings)
        }
    }

    @Test
    fun saysNotNow() = test {
        val ann = Phone("ann", SLOW_READER)
        val bo = Phone("bo")
        befriend(ann, bo)
        ann.calls.start(ann.service.rooms.single())
        waitUntil("It never rang") { bo.stage == Call.Incoming }
        bo.calls.decline()
        assertNull(bo.calls.call)
        waitUntil("The caller wasn't told") { ann.lastWords == "bo can’t talk now." }
    }

    @Test
    fun theCallerGivesUp() = test {
        val ann = Phone("ann")
        val bo = Phone("bo", SLOW_READER)
        befriend(ann, bo)
        ann.calls.start(ann.service.rooms.single())
        waitUntil("It never rang") { bo.stage == Call.Incoming }
        // The phone has to see the caller there before it can see them leave.
        delay(200)
        ann.calls.hangUp()
        waitUntil("It kept ringing") { bo.lastWords == "Missed a call from ann." }
        assertEquals(listOf(Call.Ending.Missed), bo.bell.endings)
    }

    @Test
    fun nobodyAnswers() = test {
        val ann = Phone("ann", QUICK.copy(waitingForAnswer = 300))
        ann.service.rooms = listOf(CallRoom("room", "bo", people = listOf(who("bo"))))
        ann.calls.start(ann.service.rooms.single())
        waitUntil("It rang forever") { ann.lastWords == "No answer." }
        // I may want to call again, so this page stays.
        delay(500)
        assertEquals("No answer.", ann.lastWords)
        ann.calls.dismiss()
        assertNull(ann.calls.call)
    }

    @Test
    fun theSameInvitationTwiceRingsOnce() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        ann.calls.start(ann.service.rooms.single())
        waitUntil("It never rang") { bo.stage == Call.Incoming }
        bo.calls.decline()
        bo.calls.hearInvitation("room")
        assertNull(bo.calls.call)
    }

    @Test
    fun anInvitationToARoomThatIsNotMineDoesNotRing() = test {
        val bo = Phone("bo")
        bo.calls.hearInvitation("elsewhere")
        bo.service.rooms = listOf(CallRoom("desk", "Night desk", isGroup = true))
        bo.calls.hearInvitation("desk")
        assertEquals(emptyList(), bo.bell.shown)
    }

    @Test
    fun aDroppedLineDoesNotEndTheCall() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        connect(ann, bo)
        exchange.cutEveryLine()
        delay(1500)
        assertTrue(ann.isTalking && bo.isTalking)
        ann.calls.hangUp()
        waitUntil("Nobody noticed after the line came back") { !bo.isTalking }
    }

    @Test
    fun aGroupGoesOnWithoutMe() = test {
        val names = listOf("ann", "bo", "cy")
        val group = CallRoom("desk", "Night desk", isGroup = true, people = names.map(::who))
        val (ann, bo, cy) = names.map { Phone(it) }
        for (phone in listOf(ann, bo, cy)) phone.calls.start(group)
        waitUntil("Not everyone talks") { ann.isTalking && bo.isTalking && cy.isTalking }
        waitUntil("Somebody is missing") { phones.all { it.calls.people.size == 3 } }
        assertEquals(1, phones.sumOf { it.service.said.size }, "The chat is told once")
        ann.calls.hangUp()
        waitUntil("She's still counted") { bo.calls.people == setOf("bo", "cy") }
        assertTrue(bo.isTalking)
        // Blocked in the middle of a call.
        bo.calls.shutOut("cy")
        assertEquals(setOf("bo"), bo.calls.people)
    }

    @Test
    fun peopleIBlockedGetNoConnection() = test {
        val said = mutableListOf<CallSignal>()
        val made = mutableListOf<String>()
        val line =
            CallLine("b", scope, said::add) { person, report ->
                made += person
                PretendPeer(scope, report)
            }
        line.shutOut(setOf("a", "c"))
        line.see(setOf("a", "b", "c", "d"))
        line.hear(CallSignal("a", null, CallSignal.Ready))
        line.hear(CallSignal("a", "b", CallSignal.Offer(CallSession("offer", "x"))))
        delay(100)
        assertEquals(listOf("d"), made)
        line.shutOut(setOf("d"))
        assertEquals(emptySet(), line.people)
        assertTrue(CallSignal("b", "d", CallSignal.Left) in said)
    }

    @Test
    fun saysWhyACallCanNotStart() = test {
        val ann = Phone("ann", SLOW_READER)
        ann.service.rooms = listOf(CallRoom("room", "bo", people = listOf(who("bo"))))
        val room = ann.service.rooms.single()
        ann.service.strangers = setOf("bo")
        ann.calls.start(room)
        assertEquals("bo and I have to follow each other before we can call.", ann.lastWords)

        ann.service.strangers = emptySet()
        ann.tools.isMicrophoneAllowed = false
        ann.calls.start(room)
        assertTrue("microphone" in ann.lastWords.orEmpty())

        ann.tools.isMicrophoneAllowed = true
        ann.service.isDown = true
        ann.calls.start(room)
        assertTrue("connection" in ann.lastWords.orEmpty())

        ann.service.isDown = false
        exchange.closedTopics += "call:room"
        ann.calls.start(room)
        waitUntil("Nothing was said") { ann.lastWords == "This call isn’t open to me." }
    }

    @Test
    fun notesWaitUntilISendThem() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        connect(ann, bo)
        ann.calls.notes.words = " Asia low 21,140 "
        ann.calls.hangUp()
        val notes = ann.calls.notes.waiting.single()
        assertEquals("Asia low 21,140", notes.words)
        assertEquals("", ann.calls.notes.words)

        ann.service.isDown = true
        ann.calls.notes.send(notes)
        assertTrue(ann.calls.notes.hasFailed)
        assertEquals(listOf(notes), ann.calls.notes.waiting)
        ann.service.isDown = false
        ann.calls.notes.send(notes)
        assertEquals(emptyList(), ann.calls.notes.waiting)
        assertEquals("Asia low 21,140", CallWords.findNotes(ann.service.said.last()))
    }

    @Test
    fun theCameraTurnsTheLoudspeakerOn() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        connect(ann, bo)
        ann.tools.isCameraAllowed = false
        ann.calls.useCamera(true)
        assertEquals(false, ann.calls.call?.isCameraOn)
        assertTrue("camera" in ann.calls.problem.orEmpty())
        ann.tools.isCameraAllowed = true
        ann.calls.useCamera(true)
        assertEquals(true, ann.calls.call?.isCameraOn)
        assertEquals(true, ann.calls.call?.isLoud)
        assertNull(ann.calls.problem)
        assertIs<Call.Talking>(ann.stage)
    }

    private val Phone.media
        get() = calls.media as PretendMedia

    @Test
    fun theOtherSeesMyScreenUntilIStop() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        ann.calls.showScreen()
        assertNull(ann.calls.call, "Nothing to show it in")
        connect(ann, bo)
        ann.calls.showScreen()
        assertEquals(true, ann.calls.call?.isShowingScreen)
        assertEquals(true, ann.bell.shown.last().isShowingScreen)
        waitUntil("bo sees no screen") { bo.media.screens == setOf("ann") }
        ann.calls.hideScreen()
        assertEquals(false, ann.calls.call?.isShowingScreen)
        waitUntil("bo still sees it") { bo.media.screens.isEmpty() }
        assertTrue(ann.isTalking)
    }

    @Test
    fun thePhoneCanStopShowingMyScreen() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        connect(ann, bo)
        ann.calls.showScreen()
        waitUntil("bo sees no screen") { bo.media.screens == setOf("ann") }
        ann.media.stopScreen()
        assertEquals(false, ann.calls.call?.isShowingScreen)
        waitUntil("bo still sees it") { bo.media.screens.isEmpty() }
    }

    @Test
    fun withoutAYesNothingIsShown() = test {
        val ann = Phone("ann")
        val bo = Phone("bo")
        befriend(ann, bo)
        connect(ann, bo)
        ann.tools.isScreenAllowed = false
        ann.calls.showScreen()
        assertEquals(false, ann.calls.call?.isShowingScreen)
        assertNull(ann.calls.problem)
        ann.tools.isScreenAllowed = true
        ann.media.isScreenWorking = false
        ann.calls.showScreen()
        assertEquals(false, ann.calls.call?.isShowingScreen)
        assertTrue("screen" in ann.calls.problem.orEmpty())
        assertTrue(bo.media.screens.isEmpty())
    }
}

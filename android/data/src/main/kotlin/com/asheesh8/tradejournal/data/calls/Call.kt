package com.asheesh8.tradejournal.data.calls

import java.time.Instant
import java.util.UUID

/** A call I am in, or that is ringing. */
data class Call(
    val room: CallRoom,
    val stage: Stage,
    /** I started it. */
    val isMine: Boolean,
    val id: String = UUID.randomUUID().toString(),
    val isMuted: Boolean = false,
    val isLoud: Boolean = false,
    val isCameraOn: Boolean = false,
    /** Everyone in the call sees what I do on this phone. */
    val isShowingScreen: Boolean = false,
) {
    sealed interface Stage

    /** Someone is calling me. */
    data object Incoming : Stage

    /** I am calling someone. */
    data object Ringing : Stage

    /** Answered, and the connection isn't there yet. In a group: waiting for somebody. */
    data object Joining : Stage

    data class Talking(val since: Instant) : Stage

    /** Said for a moment, and then the call is gone. */
    data class Ended(val why: String, val how: Ending) : Stage

    val hasEnded
        get() = stage is Ended

    /** How a call came to its end, for the phone's own list of calls. */
    enum class Ending {
        HungUp,
        HungUpByThem,
        NoAnswer,
        Missed,
        AnsweredElsewhere,
        Failed,
    }
}

/** What I wrote down during a call that is over. It waits until I send it or throw it away. */
data class CallNotes(
    val room: CallRoom,
    val words: String,
    /** How long we talked. Null when we never did. */
    val seconds: Long?,
    val id: String = UUID.randomUUID().toString(),
)

/** The parts of a call that the phone itself does. */
interface CallTools {
    /** Asks the trader, if they weren't asked before. */
    suspend fun mayUseMicrophone(): Boolean

    suspend fun mayUseCamera(): Boolean

    /** The phone asks each time. Null when the trader says no. */
    suspend fun askForScreen(): ScreenConsent?

    fun openMedia(routes: List<CallRoute>): CallMedia

    /** The phone's own ringing and its sign that a call goes on. */
    val bell: CallBell
}

/** The trader's yes to showing the screen, good for one time. */
interface ScreenConsent

/** The voices and pictures of one call. */
interface CallMedia {
    var isMuted: Boolean
    var isLoud: Boolean

    fun makePeer(person: String, report: (CallPeer.News) -> Unit): CallPeer

    /** Turns my camera on or off. False when there isn't one. */
    fun showCamera(isOn: Boolean): Boolean

    /**
     * Starts showing my screen, and names the stream it is in. Null when it doesn't work. [stopped] is called when the
     * phone itself ends it, as it does once it's locked.
     */
    fun showScreen(consent: ScreenConsent, stopped: () -> Unit): String?

    fun hideScreen()

    /** Which of someone's streams is a screen. */
    fun markScreen(person: String, stream: String, isOn: Boolean)

    fun forget(person: String)

    /** The tone I hear while the other phone rings. */
    fun playRingback(isOn: Boolean)

    fun stop()
}

/** How the phone rings, and shows the call outside the app. */
interface CallBell {
    /** False when the phone may not ring, and then the app shows its own page. */
    val canRing: Boolean

    /** The call rings, started or changed. */
    fun show(call: Call)

    fun end(call: Call, how: Call.Ending)
}

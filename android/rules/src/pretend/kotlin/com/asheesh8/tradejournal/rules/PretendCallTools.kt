package com.asheesh8.tradejournal.rules

import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * A connection that carries no sound. It behaves like WebRTC about whose turn it is to speak, and
 * connects once both sides agree.
 */
class PretendPeer(
    private val scope: CoroutineScope,
    private val report: (CallPeer.News) -> Unit,
) : CallPeer {
    private val sdp = "v=0\r\na=fingerprint:sha-256 ${UUID.randomUUID()}\r\n"
    private var hasMine = false
    override var isSettled = true
        private set

    override var state = CallPeer.State.Connecting
        private set

    override suspend fun makeOffer(): CallSession {
        isSettled = false
        return CallSession("offer", sdp)
    }

    override suspend fun makeAnswer(): CallSession {
        isSettled = true
        become(CallPeer.State.Connected)
        return CallSession("answer", sdp)
    }

    override suspend fun take(session: CallSession) {
        isSettled = session.type == "answer"
        if (isSettled) become(CallPeer.State.Connected)
    }

    override suspend fun add(candidate: CallCandidate) {}

    override fun bringMine() {
        if (hasMine) return
        hasMine = true
        if (isSettled) scope.launch { report(CallPeer.WantsOffer) }
    }

    override fun restart() {}

    override fun close() {
        state = CallPeer.State.Closed
    }

    private fun become(new: CallPeer.State) {
        if (state == new) return
        state = new
        scope.launch { report(CallPeer.Changed(new)) }
    }
}

open class PretendMedia(private val scope: CoroutineScope) : CallMedia {
    override var isMuted = false
    override var isLoud = false

    override fun makePeer(person: String, report: (CallPeer.News) -> Unit): CallPeer =
        PretendPeer(scope, report)

    override fun showCamera(isOn: Boolean) = true

    /** Whose screens are shown to me. */
    var screens = emptySet<String>()
        private set

    /** The phone ends showing the screen by itself. */
    var stopScreen: () -> Unit = {}
        private set

    var isScreenWorking = true

    override fun showScreen(consent: ScreenConsent, stopped: () -> Unit): String? {
        stopScreen = stopped
        return "screen".takeIf { isScreenWorking }
    }

    override fun hideScreen() {}

    override fun markScreen(person: String, stream: String, isOn: Boolean) {
        screens = if (isOn) screens + person else screens - person
    }

    override fun forget(person: String) {}

    override fun playRingback(isOn: Boolean) {}

    override fun stop() {}
}

/** Remembers what the phone was asked to show. */
class PretendBell(override val canRing: Boolean = true) : CallBell {
    var shown = emptyList<Call>()
        private set

    var endings = emptyList<Call.Ending>()
        private set

    override fun show(call: Call) {
        shown = shown + call
    }

    override fun end(call: Call, how: Call.Ending) {
        endings = endings + how
    }
}

object PretendScreenConsent : ScreenConsent

class PretendCallTools(
    private val scope: CoroutineScope,
    override val bell: PretendBell = PretendBell(),
    private val makeMedia: () -> CallMedia = { PretendMedia(scope) },
) : CallTools {
    var isMicrophoneAllowed = true
    var isCameraAllowed = true

    override suspend fun mayUseMicrophone() = isMicrophoneAllowed

    override suspend fun mayUseCamera() = isCameraAllowed

    var isScreenAllowed = true

    override suspend fun askForScreen() = PretendScreenConsent.takeIf { isScreenAllowed }

    override fun openMedia(routes: List<CallRoute>) = makeMedia()
}

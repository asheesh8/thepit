package com.asheesh8.tradejournal.calls

import android.content.Context
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.PowerManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.data.calls.CallPeer
import com.asheesh8.tradejournal.data.calls.CallRoute
import com.asheesh8.tradejournal.data.calls.ScreenConsent
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import org.webrtc.AudioTrack
import org.webrtc.MediaConstraints
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.VideoTrack

/**
 * The voices and cameras of one call, over WebRTC: straight from phone to phone or browser. WebRTC works on threads of
 * its own, but everything here is called from the main one.
 */
class RtcMedia(
    private val context: Context,
    routes: List<CallRoute>,
    private val scope: CoroutineScope,
    /** Sends the voices to the loudspeaker, or back to the ear. */
    private val routeSound: (isLoud: Boolean) -> Unit,
) : ShownMedia {
    private val engine = RtcEngine.of(context)
    private val settings = PeerConnection.RTCConfiguration(routes.map(::describeRoute))
    private val stream = "pit-${UUID.randomUUID()}"
    private val voiceSource = engine.factory.createAudioSource(MediaConstraints())
    private val voice: AudioTrack = engine.factory.createAudioTrack("voice-${UUID.randomUUID()}", voiceSource)
    private val peers = mutableMapOf<String, RtcPeer>()
    private val screens = mutableMapOf<String, Set<String>>()
    private var camera: RtcCamera? = null
    private var screen: RtcScreen? = null
    private var ringback: ToneGenerator? = null
    private val earSensor = EarSensor(context)

    override var pictures by mutableStateOf(emptyList<RtcPicture>())
        private set

    override var mine by mutableStateOf<RtcPicture?>(null)
        private set

    init {
        settings.sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
        settings.bundlePolicy = PeerConnection.BundlePolicy.MAXBUNDLE
        settings.continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_CONTINUALLY
        earSensor.watch(true)
    }

    private fun describeRoute(route: CallRoute) =
        PeerConnection.IceServer.builder(route.addresses)
            .setUsername(route.username.orEmpty())
            .setPassword(route.password.orEmpty())
            .createIceServer()

    override var isMuted = false
        set(value) {
            field = value
            voice.setEnabled(!value)
        }

    override var isLoud = false
        set(value) {
            field = value
            routeSound(value)
            earSensor.watch(!value)
        }

    override fun makePeer(person: String, report: (CallPeer.News) -> Unit): CallPeer {
        val peer = RtcPeer(engine.factory, settings, scope, report, { findMine() })
        peer.onTrack = { track, stream -> addPicture(person, track, stream) }
        peer.onTrackGone = { id ->
            pictures = pictures.filter { it.person != person || it.trackId != id }
        }
        peers[person] = peer
        return peer
    }

    /** What everyone else gets to hear and see. */
    private fun findMine(): List<Pair<MediaStreamTrack, String>> =
        listOfNotNull(
            voice to stream,
            camera?.let { it.track to stream },
            screen?.let { it.track to it.stream },
        )

    // What the others show

    private fun addPicture(person: String, track: VideoTrack, stream: String) {
        val isScreen = stream in screens[person].orEmpty()
        pictures = pictures + RtcPicture(engine.egl, track, person, stream, isScreen)
    }

    override fun markScreen(person: String, stream: String, isOn: Boolean) {
        val now = screens[person].orEmpty()
        screens[person] = if (isOn) now + stream else now - stream
        val (marked, others) = pictures.partition { it.person == person && it.stream == stream }
        pictures = if (isOn) others + marked.map { it.asScreen() } else others
    }

    override fun forget(person: String) {
        peers -= person
        screens -= person
        pictures = pictures.filter { it.person != person }
    }

    // What I show

    override fun showCamera(isOn: Boolean): Boolean {
        if (!isOn) {
            camera?.stop()
            mine = null
            return true
        }
        val camera = camera ?: RtcCamera.open(context, engine) ?: return false
        this.camera = camera
        camera.start()
        showMine(camera)
        return true
    }

    /** I see myself as in a mirror, except through the camera on the back. */
    private fun showMine(camera: RtcCamera) {
        mine = RtcPicture(engine.egl, camera.track, isMirrored = camera.isFront)
    }

    override fun turnCameraAround() {
        camera?.turnAround { scope.launchHere { if (mine != null) camera?.let(::showMine) } }
    }

    override fun showScreen(consent: ScreenConsent, stopped: () -> Unit): String? {
        val answer = consent as? PhoneScreenConsent ?: return null
        val screen = RtcScreen(context, engine, answer) { scope.launchHere(stopped) }
        if (!screen.start()) return null
        this.screen = screen
        return screen.stream
    }

    override fun hideScreen() {
        val screen = screen ?: return
        this.screen = null
        for (peer in peers.values) peer.takeBack(screen.track)
        screen.close()
    }

    /** The soft tone that says the other phone is ringing. */
    override fun playRingback(isOn: Boolean) {
        ringback?.release()
        ringback = null
        if (!isOn) return
        try {
            ringback = ToneGenerator(AudioManager.STREAM_VOICE_CALL, RINGBACK_VOLUME)
            ringback?.startTone(ToneGenerator.TONE_SUP_RINGTONE)
        } catch (_: RuntimeException) {
            // Every tone generator of the phone is taken. The page says that it's calling too.
        }
    }

    override fun stop() {
        playRingback(false)
        earSensor.watch(false)
        pictures = emptyList()
        mine = null
        for (peer in peers.values) peer.close()
        peers.clear()
        camera?.close()
        camera = null
        screen?.close()
        screen = null
        voice.setEnabled(false)
    }

    private companion object {
        /** Out of 100. */
        const val RINGBACK_VOLUME = 50
    }
}

/** Turns the screen off while the phone is held to an ear, so a cheek presses nothing. */
private class EarSensor(context: Context) {
    private val lock =
        context
            .getSystemService(PowerManager::class.java)
            .takeIf { it.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK) }
            ?.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "pit:call")

    fun watch(isOn: Boolean) {
        val lock = lock ?: return
        if (isOn && !lock.isHeld) lock.acquire(LONGEST_CALL_MILLIS)
        if (!isOn && lock.isHeld) lock.release()
    }

    private companion object {
        /** A lock that was forgotten lets go by itself in the end. */
        const val LONGEST_CALL_MILLIS = 6 * 60 * 60 * 1000L
    }
}

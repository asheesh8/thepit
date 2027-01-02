package com.asheesh8.tradejournal.calls

import com.asheesh8.tradejournal.data.calls.CallCandidate
import com.asheesh8.tradejournal.data.calls.CallPeer
import com.asheesh8.tradejournal.data.calls.CallSession
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import org.webrtc.AddIceObserver
import org.webrtc.DataChannel
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RtpReceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.VideoTrack

/** One person's connection. */
class RtcPeer(
    factory: PeerConnectionFactory,
    settings: PeerConnection.RTCConfiguration,
    private val scope: CoroutineScope,
    private val report: (CallPeer.News) -> Unit,
    /** My own voice and camera, each with the name of the stream it belongs to. */
    private val findMine: () -> List<Pair<MediaStreamTrack, String>>,
) : CallPeer {
    var onTrack: (track: VideoTrack, stream: String) -> Unit = { _, _ -> }
    var onTrackGone: (track: String) -> Unit = {}

    override var state = CallPeer.State.Connecting
        private set

    private val given = mutableSetOf<String>()
    private val connection = factory.createPeerConnection(settings, Listener()) ?: error("No connection was made")

    override val isSettled
        get() = connection.signalingState() == PeerConnection.SignalingState.STABLE

    override suspend fun makeOffer(): CallSession {
        val offer = create { connection.createOffer(it, MediaConstraints()) }
        set { connection.setLocalDescription(it, offer) }
        return CallSession("offer", offer.description)
    }

    override suspend fun makeAnswer(): CallSession {
        val answer = create { connection.createAnswer(it, MediaConstraints()) }
        set { connection.setLocalDescription(it, answer) }
        return CallSession("answer", answer.description)
    }

    override suspend fun take(session: CallSession) {
        val isOffer = session.type == "offer"
        val isWaiting = connection.signalingState() == PeerConnection.SignalingState.HAVE_LOCAL_OFFER
        if (isOffer && isWaiting) {
            val rollback = SessionDescription(SessionDescription.Type.ROLLBACK, "")
            set { connection.setLocalDescription(it, rollback) }
        }
        val type = if (isOffer) SessionDescription.Type.OFFER else SessionDescription.Type.ANSWER
        set { connection.setRemoteDescription(it, SessionDescription(type, session.sdp)) }
    }

    override suspend fun add(candidate: CallCandidate) =
        suspendCancellableCoroutine<Unit> { waiting ->
            val observer =
                object : AddIceObserver {
                    override fun onAddSuccess() = waiting.resume(Unit)

                    override fun onAddFailure(error: String?) =
                        waiting.resumeWithException(CallPeer.Confused(error.orEmpty()))
                }
            val theirs = IceCandidate(candidate.mid.orEmpty(), candidate.line, candidate.text)
            connection.addIceCandidate(theirs, observer)
        }

    override fun bringMine() {
        for ((track, stream) in findMine()) {
            if (given.add(track.id())) connection.addTrack(track, listOf(stream))
        }
    }

    /** Stops sending one of my pictures. */
    fun takeBack(track: MediaStreamTrack) {
        val id = track.id()
        if (!given.remove(id)) return
        connection.senders.find { it.track()?.id() == id }?.let(connection::removeTrack)
    }

    override fun restart() = connection.restartIce()

    override fun close() {
        if (state == CallPeer.State.Closed) return
        state = CallPeer.State.Closed
        connection.close()
        // The page may still be drawing this person's camera, which goes away with the connection.
        scope.launch {
            delay(CLEANUP_MILLIS)
            connection.dispose()
        }
    }

    // WebRTC answers through objects like these.

    private suspend fun create(ask: (SdpObserver) -> Unit): SessionDescription =
        suspendCancellableCoroutine { waiting ->
            ask(
                object : Answer() {
                    override fun onCreateSuccess(made: SessionDescription) = waiting.resume(made)

                    override fun onCreateFailure(error: String?) =
                        waiting.resumeWithException(CallPeer.Confused(error.orEmpty()))
                }
            )
        }

    private suspend fun set(ask: (SdpObserver) -> Unit) =
        suspendCancellableCoroutine<Unit> { waiting ->
            ask(
                object : Answer() {
                    override fun onSetSuccess() = waiting.resume(Unit)

                    override fun onSetFailure(error: String?) =
                        waiting.resumeWithException(CallPeer.Confused(error.orEmpty()))
                }
            )
        }

    private abstract class Answer : SdpObserver {
        override fun onCreateSuccess(made: SessionDescription) {}

        override fun onCreateFailure(error: String?) {}

        override fun onSetSuccess() {}

        override fun onSetFailure(error: String?) {}
    }

    /** Passes on what the connection says by itself, from its thread to the main one. */
    private inner class Listener : PeerConnection.Observer {
        private fun tell(work: () -> Unit) = scope.launchHere {
            if (state != CallPeer.State.Closed) work()
        }

        override fun onRenegotiationNeeded() = tell { report(CallPeer.WantsOffer) }

        override fun onIceCandidate(candidate: IceCandidate) {
            val mine = CallCandidate(candidate.sdp, candidate.sdpMid, candidate.sdpMLineIndex)
            tell { report(CallPeer.FoundCandidate(mine)) }
        }

        override fun onConnectionChange(new: PeerConnection.PeerConnectionState) = tell {
            state =
                when (new) {
                    PeerConnection.PeerConnectionState.CONNECTED -> CallPeer.State.Connected
                    PeerConnection.PeerConnectionState.FAILED -> CallPeer.State.Lost
                    else -> CallPeer.State.Connecting
                }
            report(CallPeer.Changed(state))
        }

        override fun onAddTrack(receiver: RtpReceiver, streams: Array<out MediaStream>) {
            val track = receiver.track() as? VideoTrack ?: return
            val stream = streams.firstOrNull()?.id.orEmpty()
            tell { onTrack(track, stream) }
        }

        override fun onRemoveTrack(receiver: RtpReceiver) {
            val track = receiver.track()?.id() ?: return
            tell { onTrackGone(track) }
        }

        // Nothing here needs these.

        override fun onSignalingChange(new: PeerConnection.SignalingState?) {}

        override fun onIceConnectionChange(new: PeerConnection.IceConnectionState?) {}

        override fun onIceConnectionReceivingChange(isReceiving: Boolean) {}

        override fun onIceGatheringChange(new: PeerConnection.IceGatheringState?) {}

        override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>?) {}

        override fun onAddStream(stream: MediaStream?) {}

        override fun onRemoveStream(stream: MediaStream?) {}

        override fun onDataChannel(channel: DataChannel?) {}
    }

    private companion object {
        const val CLEANUP_MILLIS = 1_000L
    }
}

package com.asheesh8.tradejournal

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.webrtc.Camera2Enumerator
import org.webrtc.CameraVideoCapturer
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.PeerConnectionFactory
import org.webrtc.SurfaceTextureHelper
import org.webrtc.VideoTrack

/** WebRTC itself. It is large, so it starts with the first call and then stays. */
class RtcEngine private constructor(context: Context) {
    val egl: EglBase = EglBase.create()
    val factory: PeerConnectionFactory

    init {
        val options = PeerConnectionFactory.InitializationOptions.builder(context)
        PeerConnectionFactory.initialize(options.createInitializationOptions())
        factory =
            PeerConnectionFactory.builder()
                .setVideoEncoderFactory(DefaultVideoEncoderFactory(egl.eglBaseContext, true, true))
                .setVideoDecoderFactory(DefaultVideoDecoderFactory(egl.eglBaseContext))
                .createPeerConnectionFactory()
    }

    companion object {
        private var engine: RtcEngine? = null

        fun of(context: Context): RtcEngine =
            engine ?: RtcEngine(context.applicationContext).also { engine = it }
    }
}

/** For what WebRTC reports on a thread of its own. */
fun CoroutineScope.launchHere(work: () -> Unit) {
    launch { work() }
}

/** My camera, and the picture that goes out to everyone. */
class RtcCamera
private constructor(
    context: Context,
    engine: RtcEngine,
    private val capturer: CameraVideoCapturer,
    @Volatile var isFront: Boolean,
) {
    private val helper = SurfaceTextureHelper.create("camera", engine.egl.eglBaseContext)
    private val source = engine.factory.createVideoSource(false)
    val track: VideoTrack = engine.factory.createVideoTrack("camera", source)

    init {
        capturer.initialize(helper, context, source.capturerObserver)
    }

    /**
     * The smallest picture that still looks sharp on a phone, so a call doesn't eat the trader's
     * data.
     */
    fun start() {
        capturer.startCapture(640, 480, 24)
        track.setEnabled(true)
    }

    fun stop() {
        track.setEnabled(false)
        try {
            capturer.stopCapture()
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
    }

    /** [done] is called on another thread. */
    fun turnAround(done: () -> Unit) {
        val watcher =
            object : CameraVideoCapturer.CameraSwitchHandler {
                override fun onCameraSwitchDone(isFrontCamera: Boolean) {
                    isFront = isFrontCamera
                    done()
                }

                // A phone with one camera keeps showing that one.
                override fun onCameraSwitchError(error: String?) {}
            }
        capturer.switchCamera(watcher)
    }

    fun close() {
        stop()
        capturer.dispose()
        helper.dispose()
    }

    companion object {
        /** Null on a phone without a camera. The one on the front is preferred. */
        fun open(context: Context, engine: RtcEngine): RtcCamera? {
            val cameras = Camera2Enumerator(context)
            val names = cameras.deviceNames
            val name =
                names.firstOrNull(cameras::isFrontFacing) ?: names.firstOrNull() ?: return null
            val capturer = cameras.createCapturer(name, null)
            return RtcCamera(context, engine, capturer, cameras.isFrontFacing(name))
        }
    }
}

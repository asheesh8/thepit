package com.asheesh8.tradejournal

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import org.webrtc.EglBase
import org.webrtc.RendererCommon
import org.webrtc.SurfaceViewRenderer
import org.webrtc.VideoTrack

/** A camera or a shared screen, drawn as it arrives. */
class RtcPicture(
    private val egl: EglBase,
    private val track: VideoTrack,
    override val person: String? = null,
    val stream: String = "",
    override val isScreen: Boolean = false,
    private val isMirrored: Boolean = false,
) : CallPicture {
    /** Read once, because a track can't be asked any more after the call. */
    val trackId: String = track.id()

    override var shape by mutableFloatStateOf(1.6f)
        private set

    /** Told from a thread of WebRTC's own. */
    private val watcher =
        object : RendererCommon.RendererEvents {
            override fun onFirstFrameRendered() {}

            override fun onFrameResolutionChanged(width: Int, height: Int, rotation: Int) {
                if (width == 0 || height == 0) return
                val isTurned = rotation % 180 != 0
                shape = if (isTurned) height.toFloat() / width else width.toFloat() / height
            }
        }

    fun asScreen() = RtcPicture(egl, track, person, stream, isScreen = true)

    @Composable
    override fun Draw(modifier: Modifier) =
        key(this) {
            AndroidView(
                factory = { context -> SurfaceViewRenderer(context).also(::prepare) },
                modifier = modifier,
                onRelease = ::finish,
            )
        }

    private fun prepare(view: SurfaceViewRenderer) {
        view.init(egl.eglBaseContext, watcher)
        val fit =
            if (isScreen) RendererCommon.ScalingType.SCALE_ASPECT_FIT
            else RendererCommon.ScalingType.SCALE_ASPECT_FILL
        view.setScalingType(fit)
        view.setMirror(isMirrored)
        // Mine lies over theirs.
        view.setZOrderMediaOverlay(person == null)
        track.addSink(view)
    }

    private fun finish(view: SurfaceViewRenderer) {
        try {
            track.removeSink(view)
        } catch (_: IllegalStateException) {
            // The call is over, and the picture went with it.
        }
        view.release()
    }
}

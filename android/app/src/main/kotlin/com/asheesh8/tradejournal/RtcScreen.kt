package com.asheesh8.tradejournal

import android.content.ComponentCallbacks
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.hardware.display.DisplayManager
import android.media.projection.MediaProjection
import android.util.DisplayMetrics
import android.view.Display
import com.asheesh8.tradejournal.rules.ScreenConsent
import java.util.UUID
import org.webrtc.ScreenCapturerAndroid
import org.webrtc.SurfaceTextureHelper
import org.webrtc.VideoTrack

class PhoneScreenConsent(val answer: Intent) : ScreenConsent

/** What is on this phone's screen, as a picture for the others in a call. */
class RtcScreen(
    private val context: Context,
    engine: RtcEngine,
    consent: PhoneScreenConsent,
    /** The phone ended it. Called on another thread. */
    stopped: () -> Unit,
) {
    val stream = "screen-${UUID.randomUUID()}"
    private val watcher =
        object : MediaProjection.Callback() {
            override fun onStop() = stopped()
        }
    private val capturer = ScreenCapturerAndroid(consent.answer, watcher)
    private val helper = SurfaceTextureHelper.create("screen", engine.egl.eglBaseContext)
    private val source = engine.factory.createVideoSource(true)
    val track: VideoTrack = engine.factory.createVideoTrack(stream, source)

    /** The screen was turned, or the phone unfolded. */
    private val turning =
        object : ComponentCallbacks {
            override fun onConfigurationChanged(new: Configuration) {
                val (width, height) = findSize()
                capturer.changeCaptureFormat(width, height, FRAMES_PER_SECOND)
            }

            @Deprecated("Android asks for it, and never calls it any more")
            override fun onLowMemory() {}
        }

    /** False when Android won't allow it after all. */
    fun start(): Boolean {
        capturer.initialize(helper, context, source.capturerObserver)
        val (width, height) = findSize()
        try {
            capturer.startCapture(width, height, FRAMES_PER_SECOND)
        } catch (_: SecurityException) {
            helper.dispose()
            return false
        }
        context.registerComponentCallbacks(turning)
        return true
    }

    /** The whole screen, made small enough to send and still sharp enough to read a chart. */
    private fun findSize(): Pair<Int, Int> {
        val display =
            context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
        val size = DisplayMetrics()
        @Suppress("DEPRECATION") display.getRealMetrics(size)
        val scale = minOf(1f, LONGEST_SIDE / maxOf(size.widthPixels, size.heightPixels))
        return makeEven(size.widthPixels * scale) to makeEven(size.heightPixels * scale)
    }

    /** Video wants even sides. */
    private fun makeEven(side: Float) = side.toInt() / 2 * 2

    fun close() {
        context.unregisterComponentCallbacks(turning)
        capturer.stopCapture()
        capturer.dispose()
        helper.dispose()
    }

    private companion object {
        const val LONGEST_SIDE = 1600f
        const val FRAMES_PER_SECOND = 15
    }
}

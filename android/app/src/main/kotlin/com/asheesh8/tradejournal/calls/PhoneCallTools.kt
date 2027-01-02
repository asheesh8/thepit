package com.asheesh8.tradejournal.calls

import android.Manifest
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import com.asheesh8.tradejournal.PitApp
import com.asheesh8.tradejournal.data.calls.CallRoute
import com.asheesh8.tradejournal.data.calls.CallTools
import com.asheesh8.tradejournal.data.calls.ScreenConsent
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope

/** The phone's microphone, camera and ringing, for a call. */
class PhoneCallTools(
    private val app: PitApp,
    override val bell: PhoneBell,
    private val scope: CoroutineScope,
) : CallTools {
    override suspend fun mayUseMicrophone() = mayUse(Manifest.permission.RECORD_AUDIO)

    override suspend fun mayUseCamera() = mayUse(Manifest.permission.CAMERA)

    private suspend fun mayUse(permission: String): Boolean {
        val answer = ContextCompat.checkSelfPermission(app, permission)
        if (answer == PackageManager.PERMISSION_GRANTED) return true
        // Android throws when a page asks that was closed in the meantime.
        return try {
            app.askPermission?.invoke(permission) ?: false
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: IllegalStateException) {
            false
        }
    }

    override suspend fun askForScreen(): ScreenConsent? =
        try {
            app.askForScreen?.invoke()?.let(::PhoneScreenConsent)
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: IllegalStateException) {
            null
        }

    override fun openMedia(routes: List<CallRoute>) = RtcMedia(app, routes, scope, bell::useLoudspeaker)
}

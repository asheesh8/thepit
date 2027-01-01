package com.asheesh8.tradejournal

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import androidx.core.telecom.CallControlScope
import androidx.core.telecom.CallEndpointCompat
import kotlinx.coroutines.flow.first

/** Where a call is heard: at the ear, in a headset or out loud. */
class SoundRoute(context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private var isOurs = false

    /** The phone didn't take the call, so the app has to open the sound itself. */
    fun takeOver() {
        isOurs = true
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
    }

    fun giveBack() {
        if (!isOurs) return
        isOurs = false
        useOurLoudspeaker(false)
        audio.mode = AudioManager.MODE_NORMAL
    }

    suspend fun useLoudspeaker(isLoud: Boolean, line: CallControlScope?) {
        if (line == null) {
            if (isOurs) useOurLoudspeaker(isLoud)
            return
        }
        val places = line.availableEndpoints.first()
        val wanted = if (isLoud) listOf(CallEndpointCompat.TYPE_SPEAKER) else quietPlaces
        val place = wanted.firstNotNullOfOrNull { type -> places.find { it.type == type } }
        if (place != null) line.requestEndpointChange(place)
    }

    private fun useOurLoudspeaker(isLoud: Boolean) {
        if (Build.VERSION.SDK_INT < 31) {
            @Suppress("DEPRECATION")
            audio.isSpeakerphoneOn = isLoud
            return
        }
        val speaker =
            audio.availableCommunicationDevices.find {
                it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            }
        if (isLoud && speaker != null) audio.setCommunicationDevice(speaker)
        else audio.clearCommunicationDevice()
    }

    private companion object {
        /** A headset before the ear, when there is one. */
        val quietPlaces =
            listOf(
                CallEndpointCompat.TYPE_BLUETOOTH,
                CallEndpointCompat.TYPE_WIRED_HEADSET,
                CallEndpointCompat.TYPE_EARPIECE,
            )
    }
}

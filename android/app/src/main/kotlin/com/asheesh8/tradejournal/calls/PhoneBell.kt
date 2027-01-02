package com.asheesh8.tradejournal.calls

import android.content.Context
import android.net.Uri
import android.telecom.DisconnectCause
import androidx.core.telecom.CallAttributesCompat
import androidx.core.telecom.CallControlScope
import androidx.core.telecom.CallsManager
import com.asheesh8.tradejournal.CallNotifications
import com.asheesh8.tradejournal.OngoingCallService
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.CallBell
import com.asheesh8.tradejournal.data.calls.Calls
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * Tells the phone about a call, so that it rings, shows up on a watch or in a car, and makes room for another call like
 * any other. Where the phone won't have it, the call still works.
 */
class PhoneBell(private val context: Context, private val scope: CoroutineScope) : CallBell {
    /** Where the phone's own buttons end up. */
    var calls: Calls? = null

    /** The call that is shown now. */
    var current: Call? = null
        private set

    private val phoneCalls = CallsManager(context)
    private val notifications = CallNotifications(context)
    private val sound = SoundRoute(context)
    private var line: CallControlScope? = null

    override val canRing
        get() = notifications.canRing

    override fun show(call: Call) {
        val last = current
        current = call
        OngoingCallService.show(context, call)
        if (last?.id != call.id) scope.launch { register(call) }
        else if (last.stage != call.stage) line?.let { scope.launch { tellPhone(it, call) } }
    }

    private suspend fun register(call: Call) {
        try {
            phoneCalls.registerAppWithTelecom(
                CallsManager.CAPABILITY_BASELINE or CallsManager.CAPABILITY_SUPPORTS_VIDEO_CALLING
            )
            // This lasts as long as the call does.
            phoneCalls.addCall(
                describe(call),
                onAnswer = { scope.launch { calls?.answer() } },
                onDisconnect = { putDown(call) },
                onSetActive = {},
                // Another call took over, and ours can't wait on hold.
                onSetInactive = { putDown(call) },
            ) {
                hold(this, call)
            }
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: RuntimeException) {
            // Some tablets don't know calls at all, and a phone may say no.
            if (current?.id == call.id) sound.takeOver()
        }
    }

    private fun describe(call: Call) =
        CallAttributesCompat(
            displayName = call.room.name,
            address = Uri.fromParts("pit", call.room.id, null),
            direction =
                if (call.isMine) CallAttributesCompat.DIRECTION_OUTGOING else CallAttributesCompat.DIRECTION_INCOMING,
            callType = CallAttributesCompat.CALL_TYPE_AUDIO_CALL,
            // Calls with other traders stay out of the phone's own list of calls.
            isLogExcluded = true,
        )

    /** The phone took the call. Much may have happened since it was asked. */
    private fun hold(line: CallControlScope, call: Call) {
        val now = current
        line.launch {
            if (now?.id != call.id) {
                line.disconnect(DisconnectCause(DisconnectCause.LOCAL))
                return@launch
            }
            this@PhoneBell.line = line
            tellPhone(line, now)
            if (now.isLoud) sound.useLoudspeaker(true, line)
        }
        line.launch { line.isMuted.collect { if (current?.id == call.id) calls?.mute(it) } }
    }

    private suspend fun tellPhone(line: CallControlScope, call: Call) {
        val wasAnswered = !call.isMine && call.stage != Call.Incoming
        if (wasAnswered) line.answer(CallAttributesCompat.CALL_TYPE_AUDIO_CALL)
        else if (call.stage is Call.Talking) line.setActive()
    }

    /** One of the phone's own buttons ended the call. */
    private fun putDown(call: Call) {
        if (current?.id != call.id) return
        val calls = calls ?: return
        if (calls.call?.stage == Call.Incoming) calls.decline() else calls.hangUp()
    }

    override fun end(call: Call, how: Call.Ending) {
        if (current?.id != call.id) return
        val wasRinging = current?.stage == Call.Incoming
        current = null
        OngoingCallService.stop(context)
        sound.giveBack()
        val line = line ?: return
        this.line = null
        line.launch { line.disconnect(DisconnectCause(explain(how, wasRinging))) }
    }

    /** The phone only accepts these four reasons. */
    private fun explain(how: Call.Ending, wasRinging: Boolean) =
        when (how) {
            Call.Ending.HungUp -> if (wasRinging) DisconnectCause.REJECTED else DisconnectCause.LOCAL
            Call.Ending.Missed -> DisconnectCause.MISSED
            Call.Ending.HungUpByThem,
            Call.Ending.AnsweredElsewhere -> DisconnectCause.REMOTE
            Call.Ending.NoAnswer,
            Call.Ending.Failed -> DisconnectCause.LOCAL
        }

    fun useLoudspeaker(isLoud: Boolean) {
        scope.launch { sound.useLoudspeaker(isLoud, line) }
    }
}

package com.asheesh8.tradejournal

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import com.asheesh8.tradejournal.rules.Call

/** How a call looks outside the app: ringing with two buttons, or going on with one. */
class CallNotifications(private val context: Context) {
    private val notifications = NotificationManagerCompat.from(context)

    /** False when the trader told the phone not to show or ring this app's calls. */
    val canRing: Boolean
        get() {
            makeChannels()
            val channel = notifications.getNotificationChannel(RINGING) ?: return false
            val isSilenced = channel.importance < NotificationManager.IMPORTANCE_DEFAULT
            return notifications.areNotificationsEnabled() && !isSilenced
        }

    private fun makeChannels() {
        val ringing =
            NotificationChannel(RINGING, "Calls", NotificationManager.IMPORTANCE_HIGH).apply {
                val like =
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE), like)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 1000, 1000)
            }
        val ongoing =
            NotificationChannel(ONGOING, "Calls going on", NotificationManager.IMPORTANCE_LOW)
        notifications.createNotificationChannel(ringing)
        notifications.createNotificationChannel(ongoing)
    }

    fun make(call: Call): Notification {
        makeChannels()
        return if (call.stage == Call.Incoming) makeRinging(call) else makeOngoing(call)
    }

    private fun makeRinging(call: Call): Notification {
        val style =
            NotificationCompat.CallStyle.forIncomingCall(
                describe(call),
                pressing(CallButtonReceiver.DECLINE),
                opening(call, answers = true),
            )
        val notification =
            start(call, RINGING)
                .setContentText("ThePit call")
                .setStyle(style)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                // Covers a locked phone, like any call.
                .setFullScreenIntent(opening(call, answers = false), true)
                .build()
        // Rings until someone answers, not once.
        notification.flags = notification.flags or Notification.FLAG_INSISTENT
        return notification
    }

    private fun makeOngoing(call: Call): Notification {
        val hangUp = pressing(CallButtonReceiver.HANG_UP)
        val builder =
            start(call, ONGOING)
                .setContentText(if (call.stage == Call.Ringing) "Calling" else "On a call")
                .setStyle(NotificationCompat.CallStyle.forOngoingCall(describe(call), hangUp))
        val stage = call.stage
        if (stage is Call.Talking) {
            builder.setWhen(stage.since.toEpochMilli()).setUsesChronometer(true)
        }
        return builder.build()
    }

    private fun start(call: Call, channel: String) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.icon_notification)
            .setContentTitle(call.room.name)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setContentIntent(opening(call, answers = false))
            .setOngoing(true)

    private fun describe(call: Call) =
        Person.Builder().setName(call.room.name).setImportant(true).build()

    private fun opening(call: Call, answers: Boolean): PendingIntent {
        val open = Intent(context, MainActivity::class.java)
        open.putExtra(OPENS_CALL, call.id).putExtra(ANSWERS, answers)
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        // Android tells these two apart by their number, not by what is inside.
        return PendingIntent.getActivity(context, if (answers) ANSWER else OPEN, open, KEPT)
    }

    /** Hanging up doesn't need the app on the screen. */
    private fun pressing(button: String) =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, CallButtonReceiver::class.java).setAction(button),
            KEPT,
        )

    companion object {
        const val OPENS_CALL = "opens call"
        const val ANSWERS = "answers"
        const val NOTIFICATION = 3
        private const val RINGING = "calls"
        private const val ONGOING = "calls-going-on"
        private const val OPEN = 31
        private const val ANSWER = 32
        private const val KEPT = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    }
}

/** The buttons of the notification that don't open the app. */
class CallButtonReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val calls = (context.applicationContext as PitApp).bell.calls ?: return
        if (intent.action == DECLINE) calls.decline() else calls.hangUp()
    }

    companion object {
        const val DECLINE = "decline"
        const val HANG_UP = "hang up"
    }
}

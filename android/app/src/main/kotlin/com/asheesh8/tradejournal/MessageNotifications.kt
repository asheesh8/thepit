package com.asheesh8.tradejournal

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.asheesh8.tradejournal.data.notices.PushedMessage

/** Shows messages that arrived while the app was closed: the latest of each chat. */
class MessageNotifications(private val context: Context) {
    fun show(message: PushedMessage) {
        val notifications = NotificationManagerCompat.from(context)
        if (!notifications.areNotificationsEnabled()) return
        val channel = NotificationChannel(CHANNEL, "Messages", NotificationManager.IMPORTANCE_HIGH)
        notifications.createNotificationChannel(channel)
        val notification =
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.icon_notification)
                .setContentTitle(message.title)
                .setContentText(message.words)
                .setStyle(NotificationCompat.BigTextStyle().bigText(message.words))
                .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                .setContentIntent(opensChat(message.room))
                .setAutoCancel(true)
                .build()
        try {
            notifications.notify(message.room, NOTIFICATION, notification)
        } catch (_: SecurityException) {
            // The trader took the permission back just now.
        }
    }

    private fun opensChat(room: String): PendingIntent {
        val open = Intent(context, MainActivity::class.java).putExtra(OPENS_CHAT, room)
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            // Android tells two of these apart by this number, not by the chat inside.
            room.hashCode(),
            open,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        const val OPENS_CHAT = "opens chat"
        private const val CHANNEL = "messages"
        private const val NOTIFICATION = 2
    }
}

package com.asheesh8.tradejournal

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.edit
import java.time.Instant

/**
 * Reminds the trader to close the day, by itself and without a server. Android forgets its alarms
 * when the phone restarts, so the times are kept and set again.
 */
class CloseReminders(private val context: Context) : Reminders {
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val kept = context.getSharedPreferences("close-reminders", Context.MODE_PRIVATE)

    override fun plan(times: List<Instant>) {
        val millis = times.map { it.toEpochMilli() }
        if (millis != readKept()) kept.edit { putString(TIMES, millis.joinToString(",")) }
        setAlarms(millis)
    }

    /** After a restart or an update of the app. */
    fun setAgain() = setAlarms(readKept().filter { it > System.currentTimeMillis() })

    private fun readKept(): List<Long> =
        kept.getString(TIMES, "").orEmpty().split(',').mapNotNull(String::toLongOrNull)

    private fun setAlarms(millis: List<Long>) {
        for (i in 0 until MOST) {
            val alarm = alarm(i)
            val time = millis.getOrNull(i)
            // A few minutes late is fine, so the app doesn't need the permission for exact alarms.
            if (time == null) alarms.cancel(alarm)
            else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, alarm)
        }
    }

    private fun alarm(number: Int) =
        PendingIntent.getBroadcast(
            context,
            number,
            Intent(context, CloseReminderReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    /** Shows the reminder now. Android drops it when the trader didn't allow notifications. */
    fun show() {
        val notifications = NotificationManagerCompat.from(context)
        if (!notifications.areNotificationsEnabled()) return
        val channel =
            NotificationChannel(CHANNEL, "Close the day", NotificationManager.IMPORTANCE_DEFAULT)
        notifications.createNotificationChannel(channel)
        val notification =
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.icon_notification)
                .setContentTitle("Close the day")
                .setContentText("Did I keep my limits? It takes a minute.")
                .setContentIntent(opensClosing())
                .setAutoCancel(true)
                .build()
        try {
            notifications.notify(NOTIFICATION, notification)
        } catch (_: SecurityException) {
            // The trader took the permission back just now.
        }
    }

    private fun opensClosing(): PendingIntent {
        val open = Intent(context, MainActivity::class.java).putExtra(OPENS_CLOSING, true)
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            0,
            open,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        const val OPENS_CLOSING = "opens closing"
        private const val TIMES = "times"
        private const val CHANNEL = "close-the-day"
        private const val NOTIFICATION = 1
        /** As many as are ever planned at once. */
        private const val MOST = 5
    }
}

/** Wakes up for a reminder, and after the phone restarted or the app was updated. */
class CloseReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = CloseReminders(context)
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> reminders.setAgain()
            // The app's own alarm names no action.
            null -> reminders.show()
        }
    }
}

package com.asheesh8.tradejournal

import android.Manifest
import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.asheesh8.tradejournal.rules.Call

/**
 * Keeps a call going while the trader looks at another app. Android closes apps in the background,
 * but not while one of these shows a notification.
 */
class OngoingCallService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        running = this
        val shown = shown
        // Android insists on a notification, even when the call ended before this started.
        if (shown != null) appear(shown.first, shown.second)
        if (shown == null || !isWanted) finish()
        return START_NOT_STICKY
    }

    private fun appear(call: Call, notification: Notification) {
        try {
            startForeground(notification, findTypes(call))
        } catch (_: SecurityException) {
            // Answered from a watch with the app closed: Android lends the microphone later.
            startForeground(notification, PHONE_CALL)
        }
    }

    private fun startForeground(notification: Notification, types: Int) =
        ServiceCompat.startForeground(this, CallNotifications.NOTIFICATION, notification, types)

    /** What the call uses has to be named, and only what the trader allowed may be. */
    private fun findTypes(call: Call): Int {
        if (Build.VERSION.SDK_INT < 29) return PHONE_CALL
        var types = PHONE_CALL
        // Only after the trader's yes, and before the first picture of the screen is taken.
        if (call.isShowingScreen)
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
        if (Build.VERSION.SDK_INT < 30) return types
        val isListening = call.stage != Call.Incoming && isAllowed(Manifest.permission.RECORD_AUDIO)
        if (isListening) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        val isFilming = call.isCameraOn && isAllowed(Manifest.permission.CAMERA)
        if (isFilming) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        return types
    }

    private fun isAllowed(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun finish() {
        running = null
        shown = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    companion object {
        private val PHONE_CALL
            get() =
                if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL
                else 0

        private var running: OngoingCallService? = null
        private var shown: Pair<Call, Notification>? = null
        private var isWanted = false

        fun show(context: Context, call: Call) {
            val notification = CallNotifications(context).make(call)
            shown = call to notification
            isWanted = true
            running?.let {
                return it.appear(call, notification)
            }
            try {
                val start = Intent(context, OngoingCallService::class.java)
                ContextCompat.startForegroundService(context, start)
            } catch (_: IllegalStateException) {
                // Not allowed from the background just now. The phone can still ring.
                if (call.stage == Call.Incoming) notify(context, notification)
            }
        }

        private fun notify(context: Context, notification: Notification) {
            try {
                NotificationManagerCompat.from(context)
                    .notify(CallNotifications.NOTIFICATION, notification)
            } catch (_: SecurityException) {
                // The trader doesn't allow notifications, and then the app shows its own page.
            }
        }

        fun stop(context: Context) {
            isWanted = false
            running?.finish()
            NotificationManagerCompat.from(context).cancel(CallNotifications.NOTIFICATION)
        }
    }
}

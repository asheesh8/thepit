package com.asheesh8.tradejournal

import android.content.Context
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.notices.MessageLine
import com.asheesh8.tradejournal.data.notices.PushedMessage
import com.asheesh8.tradejournal.data.notices.PushedRing
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.io.File

/**
 * Google carries messages to a phone whose app is closed. It isn't asked for anything before a trader signs in, and
 * without a Google project this does nothing.
 */
class GoogleLine(context: Context, project: GoogleProject?) : MessageLine {
    private val messaging: FirebaseMessaging? = project?.let {
        val options =
            FirebaseOptions.Builder()
                .setProjectId(it.id)
                .setApplicationId(it.appId)
                .setApiKey(it.apiKey)
                .setGcmSenderId(it.senderId)
                .build()
        // Google starts the app again in the background, and then it may be set up already.
        if (FirebaseApp.getApps(context).isEmpty()) FirebaseApp.initializeApp(context, options)
        FirebaseMessaging.getInstance()
    }

    /** Without a connection this fails quietly, and the next opening asks again. */
    override fun open() {
        messaging?.register()
    }

    override fun close() {
        messaging?.unregister()
    }
}

/** Where Google hands over what it brought. Android starts this, also when the app is closed. */
class MessageService : FirebaseMessagingService() {
    private val app
        get() = application as PitApp

    override fun onRegistered(installationId: String) = app.movePhoneTo(installationId)

    override fun onMessageReceived(message: RemoteMessage) {
        PushedRing.findRoom(message.data)?.let {
            return hearCall(it)
        }
        val pushed = PushedMessage.of(message.data) ?: return
        if (app.isOnScreen) app.lookForMessages() else if (isWanted()) MessageNotifications(this).show(pushed)
    }

    private fun hearCall(room: String) {
        if (isSignedIn() && readChoices().calls) app.hearCall(room)
    }

    /** The server may not have heard yet that the trader signed out or flipped a switch. */
    private fun isWanted() = isSignedIn() && readChoices().run { messages || groups }

    private fun isSignedIn() = PhoneSecrets(this).read() != null

    private fun readChoices() = Interruptions(File(filesDir, PitApp.INTERRUPTIONS)).choices
}

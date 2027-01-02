package com.asheesh8.tradejournal

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry
import com.asheesh8.tradejournal.calls.PhoneCallTools
import com.asheesh8.tradejournal.calls.RtcMedia
import com.asheesh8.tradejournal.calls.ShownMedia
import com.asheesh8.tradejournal.data.calls.Call
import com.asheesh8.tradejournal.data.calls.CallRoom
import com.asheesh8.tradejournal.data.calls.CallTools
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.calls.LiveLine
import com.asheesh8.tradejournal.data.calls.PretendCallService
import com.asheesh8.tradejournal.data.calls.PretendCallTools
import com.asheesh8.tradejournal.data.calls.PretendExchange
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.sync.Server
import java.time.Instant
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.junit.Test

private val instruments = InstrumentationRegistry.getInstrumentation()

private fun <T> onMainThread(work: () -> T): T {
    var result: Result<T>? = null
    instruments.runOnMainSync { result = runCatching(work) }
    return checkNotNull(result).getOrThrow()
}

private fun waitUntil(what: String, millis: Long = 20_000, isSo: () -> Boolean) {
    val end = SystemClock.uptimeMillis() + millis
    while (!onMainThread(isSo)) {
        check(SystemClock.uptimeMillis() < end, what)
        SystemClock.sleep(100)
    }
}

/** Waits until it's done. */
private fun runCommand(command: String) {
    val output = instruments.uiAutomation.executeShellCommand(command)
    ParcelFileDescriptor.AutoCloseInputStream(output).use { it.readBytes() }
}

/** Two traders on this one phone, with real WebRTC between them. Only the server is made up. */
class PhoneRealCallTest {
    private val app = instruments.targetContext.applicationContext
    private val scope = MainScope()
    private val exchange = PretendExchange()
    private val bo = FloorChat.Who("bo", "bo", null)
    private val cy = FloorChat.Who("cy", "cy", null)

    private fun makeCalls(
        me: FloorChat.Who,
        other: FloorChat.Who,
        tools: CallTools = PretendCallTools(scope) { RtcMedia(app, emptyList(), scope) {} },
    ): Calls {
        val service = PretendCallService(me.name)
        service.rooms = listOf(CallRoom("room", other.name, people = listOf(other)))
        val server = Server("https://example.invalid", "") { Server.Answer(200, "{}") }
        val line = LiveLine(server, scope, dial = { exchange.dial() }) { "token" }
        return Calls(service, line, tools, scope) { me.id }
    }

    private fun allow(permission: String) = runCommand("pm grant ${app.packageName} $permission")

    private fun connect(boCalls: Calls, cyCalls: Calls) {
        onMainThread {
            scope.launch { boCalls.start(boCalls.service.findRoom("room")!!) }
            scope.launch { cyCalls.hearInvitation("room") }
        }
        waitUntil("It doesn't ring") { cyCalls.call?.stage == Call.Incoming }
        onMainThread { scope.launch { cyCalls.answer() } }
        waitUntil("Not connected") { boCalls.isTalking && cyCalls.isTalking }
    }

    private fun end(vararg everyone: Calls) {
        onMainThread { everyone.forEach(Calls::hangUp) }
        // The connections are taken apart a moment after the call.
        SystemClock.sleep(1_500)
        scope.cancel()
    }

    @Test
    fun twoPeopleTalkAndSeeEachOther() {
        allow(Manifest.permission.RECORD_AUDIO)
        allow(Manifest.permission.CAMERA)
        val boCalls = onMainThread { makeCalls(bo, cy) }
        val cyCalls = onMainThread { makeCalls(cy, bo) }
        try {
            connect(boCalls, cyCalls)
            onMainThread { scope.launch { cyCalls.useCamera(true) } }
            waitUntil("The camera doesn't arrive") { boCalls.pictures.isNotEmpty() }
            onMainThread { boCalls.hangUp() }
            waitUntil("The other side doesn't notice") { cyCalls.call?.hasEnded != false }
        } finally {
            end(boCalls, cyCalls)
        }
    }

    /** With everything of the phone's own on bo's side: its ringing, its service and its question. */
    @Test
    fun oneSeesTheScreenOfTheOther() {
        allow(Manifest.permission.RECORD_AUDIO)
        // Answers Android's question about the screen with yes.
        runCommand("appops set ${app.packageName} PROJECT_MEDIA allow")
        val open = Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val page = instruments.startActivitySync(open)
        val pitApp = app as PitApp
        val boCalls = onMainThread { makeCalls(bo, cy, PhoneCallTools(pitApp, pitApp.bell, scope)) }
        val cyCalls = onMainThread { makeCalls(cy, bo) }
        try {
            onMainThread { pitApp.bell.calls = boCalls }
            connect(boCalls, cyCalls)
            onMainThread { scope.launch { boCalls.showScreen() } }
            waitUntil("The screen isn't shown") { boCalls.call?.isShowingScreen == true }
            waitUntil("The screen doesn't arrive") { cyCalls.pictures.any { it.isScreen } }
            check(boCalls.problem == null, "It says: ${boCalls.problem}")
            onMainThread { boCalls.hideScreen() }
            waitUntil("The screen stays") { cyCalls.pictures.isEmpty() }
            check(boCalls.isTalking, "The call ended with the screen")
        } finally {
            end(boCalls, cyCalls)
            onMainThread { page.finish() }
            runCommand("appops set ${app.packageName} PROJECT_MEDIA default")
        }
    }

    private val Calls.isTalking
        get() = call?.stage is Call.Talking

    private val Calls.pictures
        get() = (media as? ShownMedia)?.pictures.orEmpty()
}

/** What the phone itself shows of a call. */
class PhoneBellTest {
    private val app = instruments.targetContext.applicationContext as PitApp
    private val notifications = app.getSystemService(NotificationManager::class.java)
    private val room = CallRoom("room", "marcus")

    private fun findShown() =
        notifications.activeNotifications.find { it.id == CallNotifications.NOTIFICATION }?.notification

    @Test
    fun ringsGoesOnAndEnds() {
        if (Build.VERSION.SDK_INT >= 33) {
            val permission = Manifest.permission.POST_NOTIFICATIONS
            runCommand("pm grant ${app.packageName} $permission")
        }
        val ringing = Call(room, Call.Incoming, isMine = false)
        onMainThread { check(app.bell.canRing, "It can't ring") }
        try {
            onMainThread { app.bell.show(ringing) }
            waitUntil("It doesn't ring") { findShown()?.channelId == "calls" }
            val shown = checkNotNull(findShown())
            same("marcus", shown.extras.getString(Notification.EXTRA_TITLE))
            check(shown.fullScreenIntent != null, "It doesn't cover a locked phone")

            val talking = ringing.copy(stage = Call.Talking(Instant.now()))
            onMainThread { app.bell.show(talking) }
            waitUntil("It still rings") { findShown()?.channelId == "calls-going-on" }
        } finally {
            onMainThread { app.bell.end(ringing, Call.Ending.HungUp) }
        }
        waitUntil("It stays after the end") { findShown() == null }
    }
}

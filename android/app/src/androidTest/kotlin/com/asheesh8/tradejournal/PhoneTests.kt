package com.asheesh8.tradejournal

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.asheesh8.tradejournal.data.notices.PushedMessage
import com.asheesh8.tradejournal.data.sync.Server
import java.io.File
import java.time.Instant
import org.junit.Rule
import org.junit.Test

private val instruments = InstrumentationRegistry.getInstrumentation()

private fun shell(command: String) =
    ParcelFileDescriptor.AutoCloseInputStream(instruments.uiAutomation.executeShellCommand(command)).use {
        it.readBytes()
    }

/** The real app on a real or simulated phone, with the phone's own Back, keyboard and pictures of the whole screen. */
class PhoneStage(private val rule: ComposeTestRule) : Stage(rule) {
    private val app = instruments.targetContext.applicationContext as PitApp
    private var running: ActivityScenario<MainActivity>? = null

    override fun open(arguments: List<String>) {
        quit()
        running =
            ActivityScenario.launch(
                Intent(app, MainActivity::class.java).putExtra("arguments", arguments.toTypedArray())
            )
        rule.waitForIdle()
    }

    override fun quit() {
        running?.close()
        running = null
        app.pit = null
    }

    override fun back() {
        rule.waitForIdle()
        waitForFocus()
        instruments.uiAutomation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
        SystemClock.sleep(700)
        rule.waitForIdle()
    }

    override fun shot(name: String) {
        if (rule.mainClock.autoAdvance) rule.waitForIdle()
        SystemClock.sleep(700)
        shell("screencap -p $SHOTS/$name.png")
    }

    /** Gives up quietly after five seconds: the tap that follows says what is wrong. */
    override fun waitForKeyboard() {
        val end = SystemClock.uptimeMillis() + 5_000
        fun isOpen() = "mInputShown=true" in shell("dumpsys input_method").decodeToString()
        while (!isOpen() && SystemClock.uptimeMillis() < end) SystemClock.sleep(100)
        SystemClock.sleep(700)
        rule.waitForIdle()
    }

    // Android 8 and 9 have no such switch for people, and stay light.
    override fun night(on: Boolean) {
        shell("cmd uimode night ${if (on) "yes" else "no"}")
        SystemClock.sleep(1000)
    }

    override fun wait(what: String, until: () -> Boolean) {
        val end = SystemClock.uptimeMillis() + 10_000
        while (!until()) {
            if (SystemClock.uptimeMillis() > end) {
                shell("screencap -p $SHOTS/FAILED-${what.filter { it.isLetterOrDigit() }.take(40)}.png")
                throw AssertionError("$what. ${describeApp()}")
            }
            // Work that came back from another thread waits for the clock to move.
            if (rule.mainClock.autoAdvance) rule.mainClock.advanceTimeByFrame()
            rule.waitForIdle()
            SystemClock.sleep(20)
        }
    }

    /** Android gives the Back button to whatever has the focus, and something of its own may hold it for a moment. */
    private fun waitForFocus() {
        var hasFocus = false
        wait("The app doesn't have the focus") {
            running?.onActivity { hasFocus = it.hasWindowFocus() }
            hasFocus
        }
    }

    /** What a picture of a failure doesn't show. */
    private fun describeApp(): String {
        val floor = app.pit?.floor ?: return "No app"
        val page = "On ${floor.top}, ${floor.path.size} deep, ${floor.chats?.size} chats"
        val unread = floor.chats.orEmpty().filter(floor::isNew).map { it.name }
        return "$page, unread: $unread, problem: ${floor.problem}, the app is ${running?.state}"
    }

    override fun pass(millis: Long) = repeat((millis / 50).toInt()) { rule.mainClock.advanceTimeBy(50) }

    override fun freeze(frozen: Boolean) {
        rule.mainClock.autoAdvance = !frozen
        if (!frozen) rule.waitForIdle()
    }

    override val density
        get() = Density(app)

    override fun touch(node: SemanticsNodeInteraction, at: (Int) -> Offset) {
        node.performTouchInput { click(at(width)) }
    }

    override fun down(node: SemanticsNodeInteraction) {
        node.performTouchInput { down(center) }
    }

    override fun lift() {
        rule.onRoot().performTouchInput { up() }
    }

    companion object {
        const val SHOTS = "/data/local/tmp/shots"
    }
}

private fun play(rule: ComposeTestRule, largeText: Boolean, play: Stage.() -> Unit) {
    shell("mkdir -p ${PhoneStage.SHOTS}")
    letTheAppNotify()
    if (largeText) {
        shell("settings put system font_scale 2.0")
        SystemClock.sleep(1500)
    }
    val stage = PhoneStage(rule)
    try {
        stage.play()
    } finally {
        stage.quit()
        if (largeText) {
            shell("settings put system font_scale 1.0")
            SystemClock.sleep(1500)
        }
    }
}

class PhoneCheckInTest : CheckInFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneScreenTest : ScreenFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhonePropAccountTest : PropAccountFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneAccountTest : AccountFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneFloorTest : FloorFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneStrategyTest : StrategyFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneBossTest : BossFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneNeedsTest : NeedsFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneTodayTest : TodayFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneNoticeTest : NoticeFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneCallTest : CallFlows() {
    @get:Rule val rule = createEmptyComposeRule()

    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

/** The reminder to close the day, as the phone itself shows it. */
class PhoneReminderTest {
    private val app = instruments.targetContext
    private val notifications = app.getSystemService(NotificationManager::class.java)

    @Test
    fun showsAReminderThatOpensTheClosing() {
        letTheAppNotify()
        try {
            app.sendBroadcast(Intent(app, CloseReminderReceiver::class.java))
            waitFor("No reminder") { notifications.activeNotifications.isNotEmpty() }
            val shown = notifications.activeNotifications.single().notification
            same("Close the day", shown.extras.getString(Notification.EXTRA_TITLE))
            check(shown.contentIntent != null, "A tap does nothing")
        } finally {
            notifications.cancelAll()
        }
    }

    @Test
    fun setsItsAlarmsAgain() {
        val reminders = CloseReminders(app)
        try {
            reminders.plan(listOf(Instant.now().plusSeconds(3600), Instant.now().plusSeconds(7200)))
            waitFor("No alarms were set") { countAlarms() == 2 }
            CloseReminderReceiver().onReceive(app, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
            same(2, countAlarms())
            reminders.plan(emptyList())
            waitFor("The alarms are still set") { countAlarms() == 0 }
        } finally {
            reminders.plan(emptyList())
        }
    }

    /** The phone's own list of what is waiting, which names whose each alarm is. */
    private fun countAlarms(): Int {
        val waiting = shell("dumpsys alarm").decodeToString().lines()
        return waiting.count { it.trim().startsWith("RTC_WAKEUP #") && app.packageName in it }
    }
}

/** A message that Google brought while the app was closed. */
class PhoneMessageTest {
    private val app = instruments.targetContext
    private val notifications = app.getSystemService(NotificationManager::class.java)

    @Test
    fun keepsTheLatestOfEachChat() {
        letTheAppNotify()
        val messages = MessageNotifications(app)
        try {
            messages.show(PushedMessage("room 1", "bo", "First"))
            messages.show(PushedMessage("room 1", "bo", "Second"))
            messages.show(PushedMessage("room 2", "cy in Desk", "Third"))
            waitFor("Not both chats") { countShown("Second") == 1 && countShown("Third") == 1 }
            same(0, countShown("First"))
        } finally {
            notifications.cancelAll()
        }
    }

    private fun countShown(words: String) =
        notifications.activeNotifications.count {
            it.notification.extras.getString(Notification.EXTRA_TEXT) == words
        }
}

private fun waitFor(what: String, until: () -> Boolean) {
    val end = SystemClock.uptimeMillis() + 10_000
    while (!until()) {
        check(SystemClock.uptimeMillis() < end, what)
        SystemClock.sleep(200)
    }
}

/** From Android 13 on the phone asks first, in a window of its own that no test can answer. */
private fun letTheAppNotify() {
    if (Build.VERSION.SDK_INT < 33) return
    instruments.uiAutomation.grantRuntimePermission(
        instruments.targetContext.packageName,
        Manifest.permission.POST_NOTIFICATIONS,
    )
}

/** The sign-in, locked with the phone's own key store. */
class PhoneSecretsTest {
    private val app = instruments.targetContext
    private val session = Server.Session("user", "trader@example.com", "access", "refresh", 5)

    @Test
    fun keepsASignInLocked() {
        val secrets = PhoneSecrets(app)
        val file = File(app.noBackupFilesDir, "session")
        try {
            check(secrets.save(session), "Not saved")
            same(session, PhoneSecrets(app).read())
            check("trader" !in file.readBytes().decodeToString(), "The sign-in can be read from the file")
            file.writeBytes(file.readBytes().also { it[20] = (it[20] + 1).toByte() })
            same(null, PhoneSecrets(app).read())
        } finally {
            secrets.save(null)
        }
        same(null, PhoneSecrets(app).read())
    }

    /** The feed needs this one, and Java on a computer doesn't have it, so only a phone can tell. */
    @Test
    fun canAskForAChange() {
        (java.net.URL("https://localhost").openConnection() as java.net.HttpURLConnection).requestMethod = "PATCH"
    }
}

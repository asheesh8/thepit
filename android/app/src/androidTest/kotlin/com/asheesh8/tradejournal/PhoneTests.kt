package com.asheesh8.tradejournal

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule

private val instruments = InstrumentationRegistry.getInstrumentation()
private fun shell(command: String) = ParcelFileDescriptor.AutoCloseInputStream(instruments.uiAutomation.executeShellCommand(command)).use { it.readBytes() }

/** The real app on a real or simulated phone, with the phone's own Back, keyboard and pictures of the whole screen. */
class PhoneStage(private val rule: ComposeTestRule) : Stage(rule) {
    private val app = instruments.targetContext.applicationContext as PitApp
    private var running: ActivityScenario<MainActivity>? = null

    override fun open(arguments: List<String>) {
        quit()
        running = ActivityScenario.launch(Intent(app, MainActivity::class.java).putExtra("arguments", arguments.toTypedArray()))
        rule.waitForIdle()
    }
    override fun quit() { running?.close(); running = null; app.pit = null }
    override fun back() {
        rule.waitForIdle()
        instruments.uiAutomation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
        SystemClock.sleep(700)
        rule.waitForIdle()
    }
    override fun shot(name: String) {
        if (rule.mainClock.autoAdvance) rule.waitForIdle()
        SystemClock.sleep(350)
        shell("screencap -p $SHOTS/$name.png")
    }
    override fun wait(what: String, until: () -> Boolean) {
        val end = SystemClock.uptimeMillis() + 10_000
        while (!until()) {
            if (SystemClock.uptimeMillis() > end) { shell("screencap -p $SHOTS/FAILED-${what.filter { it.isLetterOrDigit() }.take(40)}.png"); throw AssertionError(what) }
            rule.waitForIdle()
            SystemClock.sleep(20)
        }
    }
    override fun pass(millis: Long) = repeat((millis / 50).toInt()) { rule.mainClock.advanceTimeBy(50) }
    override fun freeze(frozen: Boolean) { rule.mainClock.autoAdvance = !frozen; if (!frozen) rule.waitForIdle() }
    override val density get() = Density(app)
    override fun touch(node: SemanticsNodeInteraction, at: (Int) -> Offset) { node.performTouchInput { click(at(width)) } }
    override fun down(node: SemanticsNodeInteraction) { node.performTouchInput { down(center) } }
    override fun lift() { rule.onRoot().performTouchInput { up() } }

    companion object { const val SHOTS = "/data/local/tmp/shots" }
}

private fun play(rule: ComposeTestRule, largeText: Boolean, play: Stage.() -> Unit) {
    shell("mkdir -p ${PhoneStage.SHOTS}")
    shell("settings put system font_scale ${if (largeText) "2.0" else "1.0"}")
    SystemClock.sleep(if (largeText) 1500 else 200)
    val stage = PhoneStage(rule)
    try { stage.play() } finally { stage.quit(); if (largeText) shell("settings put system font_scale 1.0") }
}

class PhoneCheckInTest : CheckInFlows() {
    @get:Rule val rule = createEmptyComposeRule()
    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

class PhoneScreenTest : ScreenFlows() {
    @get:Rule val rule = createEmptyComposeRule()
    override fun on(largeText: Boolean, play: Stage.() -> Unit) = play(rule, largeText, play)
}

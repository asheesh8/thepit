package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.width
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.wait
import java.util.TimeZone

private val SemanticsNodeInteraction.exists
    get() =
        try {
            fetchSemanticsNode()
            true
        } catch (_: AssertionError) {
            false
        } catch (_: IllegalStateException) {
            false
        }

/** A phone with the app on it, real or drawn on a computer, and a hand that taps what it reads. */
abstract class Stage(private val nodes: SemanticsNodeInteractionsProvider) {
    /** Friday, January 1, 2027, 10:07 in New York. */
    private val friday = "2027-01-01T15:07:00Z"

    protected abstract fun open(arguments: List<String>)

    /** Closes the app, as if the phone had run out of memory. */
    abstract fun quit()

    abstract fun back()

    abstract fun shot(name: String)

    /** The keyboard pushes a page up as it opens, so a tap before that can land beside its button. */
    open fun waitForKeyboard() {}

    /** Sets the phone to dark, or back. */
    abstract fun night(on: Boolean)

    protected abstract fun wait(what: String, until: () -> Boolean)

    /** Lets this much time pass, and no more. */
    protected abstract fun pass(millis: Long)

    protected abstract fun freeze(frozen: Boolean)

    protected abstract val density: Density

    /** A tap on this node, at a point given its width. */
    protected abstract fun touch(node: SemanticsNodeInteraction, at: (width: Int) -> Offset)

    /** A finger down in the middle of this node, which stays there until [lift]. */
    protected abstract fun down(node: SemanticsNodeInteraction)

    protected abstract fun lift()

    /** Plays this with the phone set to another city. */
    fun inZone(name: String, play: () -> Unit) {
        val was = TimeZone.getDefault()
        TimeZone.setDefault(TimeZone.getTimeZone(name))
        try {
            play()
            quit()
        } finally {
            TimeZone.setDefault(was)
        }
    }

    fun launch(vararg extra: String, at: String = friday) = open(listOf("-at", at) + extra)

    private fun words(node: androidx.compose.ui.semantics.SemanticsNode): String {
        val said = node.config.getOrNull(SemanticsProperties.ContentDescription)
        return (said ?: node.config.getOrNull(SemanticsProperties.Text)?.map { it.text } ?: emptyList())
            .joinToString(" ")
            .replace('\u00A0', ' ')
    }

    private fun button(name: String, match: (String) -> Boolean) =
        nodes.onAllNodes(hasClickAction() and SemanticsMatcher(name) { match(words(it)) }).onFirst()

    private fun press(button: SemanticsNodeInteraction, name: String) {
        wait("No button: $name") { button.exists }
        // Only reached by scrolling when the list is long. Everything else is already on the page.
        try {
            button.performScrollTo()
        } catch (_: AssertionError) {} catch (_: IllegalStateException) {}
        button.performClick()
    }

    fun tap(label: String) = press(button(label) { it == label }, label)

    fun tapStarting(start: String) = press(button(start) { it.startsWith(start) }, "$start…")

    /** Any button that says this somewhere. */
    fun open(text: String) = press(button(text) { text in it }, "…$text…")

    /** The way back at the top of a page. */
    fun goBack() = press(nodes.onNode(hasTestTag("back")), "Back")

    fun part(name: String) = press(nodes.onNode(hasTestTag("part $name")), "part $name")

    /** A list keeps a few old rows to use again, which aren't placed anywhere. */
    fun gone(text: String) =
        wait("Still on screen: $text") {
            !nodes.onAllNodes(SemanticsMatcher(text) { text in words(it) && it.layoutInfo.isPlaced }).onFirst().exists
        }

    fun tab(name: String) = press(nodes.onNode(hasTestTag("tab $name")), "tab $name")

    fun tapTag(tag: String) = press(nodes.onNode(hasTestTag(tag)), tag)

    fun type(digits: String) {
        for (digit in digits) tapTag("key $digit")
    }

    /** Where a button stands on the screen, in dp. */
    fun placeOf(label: String): Rect {
        offers(label)
        val pixels = button(label) { it == label }.fetchSemanticsNode().boundsInRoot
        val scale = density.density
        return Rect(pixels.left / scale, pixels.top / scale, pixels.right / scale, pixels.bottom / scale)
    }

    fun dragUp(label: String, by: Float) {
        offers(label)
        val way = Offset(0f, -by * density.density)
        button(label) { it == label }.performTouchInput { swipe(center, center + way, durationMillis = 400) }
    }

    fun sees(label: String) = button(label) { it == label }.exists

    fun offers(label: String) = wait("No button: $label") { sees(label) }

    fun cannot(label: String) {
        offers(label)
        button(label) { it == label }.assertIsNotEnabled()
    }

    fun says(text: String) =
        wait("Not on screen: $text") { nodes.onAllNodes(SemanticsMatcher(text) { text in words(it) }).onFirst().exists }

    fun saysLike(pattern: String) =
        wait("Not on screen: $pattern") {
            nodes.onAllNodes(SemanticsMatcher(pattern) { Regex(pattern).containsMatchIn(words(it)) }).onFirst().exists
        }

    /** Types into a field, in place of what was there. */
    fun write(text: String, into: String, becomes: String = text) {
        val field =
            nodes.onNode(
                hasSetTextAction() and
                    SemanticsMatcher(into) {
                        it.config.getOrNull(SemanticsProperties.ContentDescription)?.contains(into) == true
                    }
            )
        wait("No field: $into") { field.exists }
        field.performClick()
        if (said(field).isNotEmpty()) field.performTextReplacement(text) else field.performTextInput(text)
        // A password only shows its length.
        wait("$into should say $becomes") { said(field).let { it == becomes || it == "•".repeat(becomes.length) } }
    }

    private fun said(field: SemanticsNodeInteraction) =
        field.fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()

    val sentence: String
        get() {
            val at = nodes.onNode(hasTestTag("sentence"))
            wait("No sentence") { at.exists }
            return words(at.fetchSemanticsNode())
        }

    /** Taps the sentence this far along its first line. */
    fun tapSentence(along: Float) =
        touch(nodes.onNode(hasTestTag("sentence"))) { width -> Offset(width * along, 26 * density.density) }

    open fun up() {
        nodes
            .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
            .onFirst()
            .performTouchInput { swipeUp(startY = centerY, endY = top + height * 0.1f) }
    }

    /** Holds the button for this long. [during] runs just before letting go. */
    fun hold(millis: Long = 1500, tag: String = "hold", during: () -> Unit = {}) {
        val button = nodes.onNode(hasTestTag(tag))
        wait("Nothing to hold") { button.exists }
        freeze(true)
        down(button)
        pass(millis)
        during()
        // Once it is signed the button is gone, but the finger is still down.
        lift()
        freeze(false)
    }

    fun lose(digits: String, want: String) {
        tap("Lost")
        type(digits)
        tap("I lost $$digits")
        tap("MNQ")
        tap("in my plan")
        tap("left it alone")
        tap(want)
    }
}

fun check(that: Boolean, otherwise: String) {
    if (!that) throw AssertionError(otherwise)
}

fun same(one: Any?, other: Any?) = check(one == other, "Expected <$one> but was <$other>")

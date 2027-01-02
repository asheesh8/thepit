package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.answer
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.spoken
import kotlin.math.floor

/** Sets the sentence as large as it will go in the space above the answers. Every number is in dp. */
class SentenceLayout private constructor(val size: Float, val words: List<Word>, val height: Float) {
    data class Word(val text: String, val phrase: Phrase, val x: Float, val y: Float, val width: Float)

    /** The word on the tapped line that the finger is on, or the one just before the gap it is in. */
    fun wordAt(x: Float, y: Float): Word? =
        words
            .lastOrNull { y >= it.y && y < it.y + lineHeight(size) && x >= it.x }
            ?.takeIf { x < it.x + it.width + size * 0.3f }

    companion object {
        const val SMALLEST = 24f

        fun lineHeight(size: Float) = size * (if (size >= 76) 0.95f else if (size >= 50) 0.99f else 1.03f)

        /** With a [floor], the sentence stays at least that large and may be taller than the space. */
        fun fit(
            phrases: List<Phrase>,
            width: Float,
            height: Float,
            largest: Float,
            floor: Float = SMALLEST,
            measure: (String, Boolean) -> Float,
        ): SentenceLayout {
            var size = largest
            while (true) {
                val (words, tall, tooWide) = place(phrases, width, size, measure)
                if (size <= SMALLEST || !tooWide && (size <= floor || tall <= height))
                    return SentenceLayout(size, words, tall)
                size -= 1
            }
        }

        private fun place(
            phrases: List<Phrase>,
            width: Float,
            size: Float,
            measure: (String, Boolean) -> Float,
        ): Triple<List<Word>, Float, Boolean> {
            val space = measure(" ", false) * size
            val line = lineHeight(size)
            val placed = mutableListOf<Word>()
            var x = 0f
            var y = 0f
            var tooWide = false
            fun add(text: String, phrase: Phrase) {
                var wide =
                    if (phrase.isBlank) minOf(width * 0.93f, maxOf(size * 2.4f, 130f))
                    else measure(text, phrase.bold) * size
                if (phrase.isBlank && x > 0 && x + wide > width && width - x >= maxOf(size * 1.9f, 100f))
                    wide = width - x
                if (x > 0 && x + wide > width) {
                    x = 0f
                    y += line
                }
                if (wide > width) tooWide = true
                placed += Word(text, phrase, x, y, wide)
                x += wide + space
            }
            for (phrase in phrases) {
                if (phrase.startsParagraph && placed.isNotEmpty()) {
                    x = 0f
                    y += line * 1.45f
                }
                if (phrase.isBlank) add("", phrase)
                else phrase.text.split(" ").filter { it.isNotEmpty() }.forEach { add(it, phrase) }
            }
            return Triple(placed, if (placed.isEmpty()) 0f else y + line, tooWide)
        }
    }
}

/**
 * The sentence, filling the space it is given. With [change], a tap on the trader's own words asks that question again.
 */
@Composable
fun SentenceView(
    phrases: List<Phrase>,
    largest: Float,
    modifier: Modifier = Modifier,
    scrolls: Boolean = false,
    change: ((Step) -> Unit)? = null,
) {
    val ruler = rememberRuler()
    val mark = LocalSurface.current.mark
    val answered = Step.entries.filter { step -> phrases.any { it.answers == step } }
    BoxWithConstraints(
        modifier.testTag("sentence").clearAndSetSemantics {
            contentDescription = phrases.spoken
            if (change != null)
                customActions = answered.map { step ->
                    CustomAccessibilityAction("Change ${step.title}") {
                        change(step)
                        true
                    }
                }
        }
    ) {
        // At the largest text sizes, keep the words large and scroll the earlier ones up out of the way.
        val floor =
            if (scrolls && LocalDensity.current.fontScale >= 1.5f) minOf(36f, largest) else SentenceLayout.SMALLEST
        val width = maxWidth.value
        val height = maxHeight.value
        val layout =
            remember(phrases, width, height, largest, floor) {
                SentenceLayout.fit(phrases, width, height, largest, floor, ruler::measure)
            }
        val size = layout.size
        val line = SentenceLayout.lineHeight(size)
        val box = (line - size * LINE_BOX) / 2
        val over = layout.height > height
        // Whole lines only, so no line is cut in half at the top.
        val shown =
            if (over && scrolls) maxOf(1f, floor((height - size * 0.1f) / line)) * line + size * 0.03f else height
        val scroll = rememberScrollState()
        LaunchedEffect(phrases, over, scroll.maxValue) { scroll.scrollTo(if (over && scrolls) scroll.maxValue else 0) }
        Box(Modifier.fillMaxWidth().height(shown.dp).let { if (over) it.verticalScroll(scroll) else it }) {
            val answer by rememberUpdatedState(change)
            // One place listens for the whole sentence, so the gaps between an answer's words count as part of it.
            val tap =
                if (change == null) Modifier
                else
                    Modifier.pointerInput(layout) {
                        detectTapGestures { at ->
                            layout.wordAt(at.x.toDp().value, at.y.toDp().value)?.phrase?.answers?.let {
                                answer?.invoke(it)
                            }
                        }
                    }
            Box(Modifier.size(width.dp, (layout.height + if (over) size * 0.1f else 0f).dp).then(tap)) {
                layout.words.forEachIndexed { i, word ->
                    key(i) {
                        if (word.phrase.isBlank) {
                            // A blank alone on its line sits up close to the words it finishes.
                            val lift = if (word.x == 0f && word.y > 0) size * 0.3f else 0f
                            Box(
                                Modifier.offset(word.x.dp, (word.y + box + size * 1.025f - 1 - lift).dp)
                                    .size(word.width.dp, 4.dp)
                                    .background(mark)
                            )
                        } else {
                            BasicText(
                                word.text,
                                Modifier.offset(word.x.dp, (word.y + box).dp)
                                    .wrapContentSize(Alignment.TopStart, unbounded = true),
                                style(size.dp.fixed, if (word.phrase.bold) Bold else Regular, TRACKING),
                                softWrap = false,
                                maxLines = 1,
                                overflow = TextOverflow.Visible,
                            )
                        }
                    }
                }
            }
        }
    }
}

/** A bold statement in the sentence's own tight lines. */
@Composable
fun Statement(text: String, size: Float) {
    val ruler = rememberRuler()
    val phrases = remember(text) { listOf(Phrase(text, bold = true)) }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val width = maxWidth.value
        val layout =
            remember(text, width, size) { SentenceLayout.fit(phrases, width, size * 5, size, measure = ruler::measure) }
        SentenceView(phrases, size, Modifier.fillMaxWidth().height(layout.height.dp))
    }
}

/** How large these words are at the phone's text size. Big words are already big, so they grow less than small ones. */
@Composable
fun grownSize(size: Int): Float {
    val most =
        when {
            size >= 42 -> 1.15f
            size >= 30 -> 1.35f
            else -> 2f
        }
    return size * minOf(LocalDensity.current.fontScale, most)
}

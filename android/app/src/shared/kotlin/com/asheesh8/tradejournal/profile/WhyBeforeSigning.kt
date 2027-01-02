package com.asheesh8.tradejournal.profile

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Step
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Medium
import com.asheesh8.tradejournal.shared.SentenceLayout
import com.asheesh8.tradejournal.shared.SentenceView
import com.asheesh8.tradejournal.shared.rememberRuler
import com.asheesh8.tradejournal.shared.style

/** Why I trade, in one small line over the sentence I am about to sign. Null when I haven't written it. */
@Composable
fun lineWithWhy(): (@Composable () -> Unit)? {
    val why = LocalPit.current.store.why ?: return null
    return {
        val words = buildAnnotatedString {
            append("I do this ")
            withStyle(SpanStyle(fontWeight = Bold)) { append(why.ended) }
        }
        BasicText(
            words,
            style = style(17.sp, Medium).copy(lineHeight = 1.2.em),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** A sentence with one small thing above it. The sentence matters more, so that stays away when both don't fit. */
@Composable
fun SentenceUnder(
    above: (@Composable () -> Unit)?,
    phrases: List<Phrase>,
    largest: Float,
    modifier: Modifier = Modifier,
    change: ((Step) -> Unit)? = null,
) =
    BoxWithConstraints(modifier) {
        val line = ABOVE_HEIGHT * LocalDensity.current.fontScale
        val hasRoom = above != null && fits(phrases, largest, maxWidth, maxHeight - line)
        Column {
            if (above != null && hasRoom) Box(Modifier.height(line)) { above() }
            SentenceView(
                phrases,
                largest,
                Modifier.weight(1f).fillMaxWidth(),
                scrolls = true,
                change = change,
            )
        }
    }

private val ABOVE_HEIGHT = 50.dp

@Composable
private fun fits(phrases: List<Phrase>, largest: Float, width: Dp, height: Dp): Boolean {
    val ruler = rememberRuler()
    return remember(phrases, largest, width, height) {
        SentenceLayout.fit(phrases, width.value, height.value, largest, measure = ruler::measure).height <= height.value
    }
}

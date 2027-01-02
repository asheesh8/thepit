package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.read
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Look
import com.asheesh8.tradejournal.shared.Ruler
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.SentenceLayout
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.rememberRuler
import kotlin.math.floor

/** One page to keep, send or print: the strategy's words and nothing else. */
@Composable
fun StrategyPictureView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val strategy = pit.playbook.findStrategy(id) ?: return LeaveMissingPage()
    val ruler = rememberRuler()
    val picture = remember(strategy) { drawStrategy(strategy, ruler) }
    val file = nameFile(strategy.name)
    Screen(
        top = {
            Behind()
            StrategyTitle("One page to keep", "Only the words of the strategy. No trades, no name.")
        },
        panel = {
            Beside({ Button("Save it", it) { platform.savePicture(picture, file) } }) {
                Button("Send it", it, outlined = true, symbol = Symbol.Share) {
                    platform.sendPicture(picture, file)
                }
            }
            Gap(4)
        },
    ) {
        Ground {
            Image(
                picture,
                "A picture of this strategy",
                Modifier.fillMaxWidth().border(1.dp, LocalLook.current.line),
                contentScale = ContentScale.FillWidth,
            )
        }
    }
}

/** "London sweep.png". Signs that a file's name can't hold become spaces. */
private fun nameFile(name: String): String {
    val words = name.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }
    return words.joinToString(" ").take(60).ifEmpty { "Strategy" } + ".png"
}

// The drawing. It is always the day's colors and mostly white, so it prints without soaking the
// paper, and it is the same
// on every phone whatever its text size.

/** The picture is laid out this wide, and drawn three times as large: 1080 pixels. */
private const val WIDTH = 360f
private const val SCALE = 3f
private const val EDGE = 26f

/** Words with their place down the page. */
private class Placed(val layout: SentenceLayout, val top: Float, val color: Color)

private class PictureLayout(private val ruler: Ruler) {
    val words = mutableListOf<Placed>()
    val rules = mutableListOf<Float>()
    /** Where the dark band at the bottom starts. Null without one. */
    var band: Float? = null
    var bottom = 28f

    fun add(phrases: List<Phrase>, largest: Float, color: Color, gap: Float) {
        val height = if (largest > 40) largest * 2.5f else Float.MAX_VALUE
        val layout =
            SentenceLayout.fit(
                phrases,
                WIDTH - 2 * EDGE,
                height,
                largest,
                floor = 12f,
                ruler::measure,
            )
        words += Placed(layout, bottom, color)
        bottom += layout.height + gap
    }
}

private fun layOut(strategy: Strategy, ruler: Ruler): PictureLayout {
    val look = Look.day
    val page = PictureLayout(ruler)
    page.add(listOf(mine(strategy.name)), 76f, look.ink, gap = 18f)
    for (line in strategy.written - setOf(StrategyLine.Mantra, StrategyLine.Notes)) {
        page.rules += page.bottom
        page.bottom += 11f
        for (sentence in strategy.read(line)) page.add(sentence, 24f, look.ink, gap = 5f)
        page.bottom += 8f
    }
    val tallEnough = WIDTH * 1.25f
    val mantra = strategy.words[StrategyLine.Mantra]
    if (mantra == null) {
        page.bottom = maxOf(page.bottom + 16f, tallEnough)
        return page
    }
    val words = listOf(mine(mantra.ended))
    val height =
        SentenceLayout.fit(
                words,
                WIDTH - 2 * EDGE,
                Float.MAX_VALUE,
                30f,
                floor = 12f,
                ruler::measure,
            )
            .height + 44f
    val band = maxOf(page.bottom + 12f, tallEnough - height)
    page.band = band
    page.bottom = band + 20f
    page.add(words, 30f, look.buttonInk, gap = 24f)
    return page
}

/** The strategy as one picture, 1080 pixels wide. */
private fun drawStrategy(strategy: Strategy, ruler: Ruler): ImageBitmap {
    val look = Look.day
    val page = layOut(strategy, ruler)
    val size = Size(WIDTH * SCALE, page.bottom * SCALE)
    val picture = ImageBitmap(size.width.toInt(), size.height.toInt())
    CanvasDrawScope().draw(Density(SCALE, 1f), LayoutDirection.Ltr, Canvas(picture), size) {
        drawRect(look.card)
        for (top in page.rules) drawRect(
            look.ink,
            Offset(EDGE, top) * SCALE,
            Size(WIDTH - 2 * EDGE, 1.2f) * SCALE,
        )
        page.band?.let { drawRect(look.button, Offset(0f, it * SCALE), size) }
        for (words in page.words) drawWords(words, ruler)
    }
    return picture
}

private fun DrawScope.drawWords(words: Placed, ruler: Ruler) {
    val layout = words.layout
    for (word in layout.words) {
        val text = ruler.layOut(word.text, word.phrase.bold, layout.size, this)
        val spare = SentenceLayout.lineHeight(layout.size) * SCALE - text.size.height
        val place = Offset((EDGE + word.x) * SCALE, (words.top + word.y) * SCALE + spare / 2)
        drawText(text, words.color, place)
    }
}

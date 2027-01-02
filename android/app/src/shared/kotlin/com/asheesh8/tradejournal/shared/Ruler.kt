package com.asheesh8.tradejournal.shared

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

const val TRACKING = -0.025f
/** The font's own line box, as a share of its size. */
const val LINE_BOX = 1.25f

/** Widths of words at size 1. The font has no optical sizes, so widths scale evenly. */
class Ruler(private val measurer: TextMeasurer) {
    private val known = HashMap<String, Float>()

    fun measure(text: String, bold: Boolean): Float =
        known.getOrPut((if (bold) "b" else "r") + text) {
            val style =
                TextStyle(
                    fontFamily = Familjen,
                    fontWeight = if (bold) Bold else Regular,
                    fontSize = 100.sp,
                    letterSpacing = TRACKING.em,
                    textMotion = TextMotion.Animated,
                )
            measurer.measure(text, style, softWrap = false, maxLines = 1, density = Density(1f, 1f)).size.width / 100f
        }

    /** One word ready to draw, for a picture that isn't on the screen. */
    fun layOut(word: String, bold: Boolean, size: Float, density: Density): TextLayoutResult {
        val weight = if (bold) Bold else Regular
        val style =
            TextStyle(fontFamily = Familjen, fontWeight = weight, fontSize = size.sp, letterSpacing = TRACKING.em)
        return measurer.measure(word, style, softWrap = false, maxLines = 1, density = density)
    }
}

@Composable
fun rememberRuler(): Ruler {
    val measurer = rememberTextMeasurer()
    return remember(measurer) { Ruler(measurer) }
}

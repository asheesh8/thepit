package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.calls.CallPicture
import com.asheesh8.tradejournal.calls.ShownMedia
import com.asheesh8.tradejournal.data.calls.CallPeer
import com.asheesh8.tradejournal.data.calls.PretendMedia
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.LocalLook
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope

/** Shows drawings in place of cameras and screens. */
class PretendShownMedia(
    scope: CoroutineScope,
    private val theyShowScreen: Boolean,
    private val theyShowCamera: Boolean,
) : PretendMedia(scope), ShownMedia {
    override var pictures by mutableStateOf(emptyList<CallPicture>())
        private set

    override var mine by mutableStateOf<CallPicture?>(null)
        private set

    override fun makePeer(person: String, report: (CallPeer.News) -> Unit): CallPeer {
        // Two cameras at most, so that a picture also shows someone without one.
        if (theyShowScreen) pictures = pictures + PretendChart(person)
        else if (theyShowCamera && pictures.isEmpty()) pictures = listOf(PretendCamera(person))
        return super.makePeer(person, report)
    }

    override fun forget(person: String) {
        pictures = pictures.filter { it.person != person }
    }

    override fun showCamera(isOn: Boolean): Boolean {
        mine = PretendCamera(person = null).takeIf { isOn }
        return true
    }

    override fun turnCameraAround() {}
}

/** What a camera on a desk might see, without being anyone. */
private class PretendCamera(override val person: String?) : CallPicture {
    override val isScreen = false
    override val shape = 0.75f

    @Composable
    override fun Draw(modifier: Modifier) {
        val look = LocalLook.current
        Canvas(modifier.background(look.line)) {
            val middle = size.width / 2
            val head = Size(size.width * 0.38f, size.width * 0.46f)
            val shoulders = Size(size.width * 0.75f, size.width * 0.8f)
            drawOval(look.soft, Offset(middle - head.width / 2, size.height * 0.27f), head)
            drawOval(
                look.soft,
                Offset(middle - shoulders.width / 2, size.height * 0.68f),
                shoulders,
            )
        }
    }
}

/** A chart someone might share: a fall through the Asia low, then back up. */
private class PretendChart(override val person: String?) : CallPicture {
    override val isScreen = true
    override val shape = 0.75f

    @Composable
    override fun Draw(modifier: Modifier) {
        Canvas(modifier.background(Color(0xFF17181A))) {
            val candle = size.width / CLOSES.size
            val low = size.height * 0.67f
            drawLine(Color(0x80FFFFFF), Offset(0f, low), Offset(size.width, low), 1.dp.toPx())
            CLOSES.zipWithNext().forEachIndexed { i, (open, close) ->
                drawCandle(i, candle, open, close)
            }
        }
    }

    private fun DrawScope.drawCandle(i: Int, width: Float, open: Float, close: Float) {
        val color = if (close < open) Color(0xFF40B399) else Color(0xFFD94D4D)
        val top = minOf(open, close) * size.height
        val height = maxOf(abs(open - close) * size.height, 2.dp.toPx())
        val left = (i + 0.7f) * width
        val middle = left + width * 0.3f
        drawRect(color, Offset(left, top), Size(width * 0.6f, height))
        val wick = 10.dp.toPx()
        drawLine(
            color,
            Offset(middle, top - wick),
            Offset(middle, top + height + wick),
            1.5.dp.toPx(),
        )
    }

    private companion object {
        val CLOSES =
            listOf(
                0.33f,
                0.30f,
                0.34f,
                0.39f,
                0.37f,
                0.44f,
                0.48f,
                0.46f,
                0.53f,
                0.58f,
                0.56f,
                0.63f,
                0.73f,
                0.77f,
                0.67f,
                0.59f,
                0.55f,
                0.56f,
                0.48f,
                0.42f,
            )
    }
}

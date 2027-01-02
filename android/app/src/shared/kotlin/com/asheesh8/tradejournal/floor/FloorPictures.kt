package com.asheesh8.tradejournal.floor

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.fixed
import kotlin.math.floor
import kotlin.math.max
import kotlinx.coroutines.CancellationException

/** Pictures seen once are kept until the app is closed, so a page that opens has them at once. */
private object PictureBox {
    private const val MOST = 60_000_000
    private val box = object : LinkedHashMap<Pair<String, Int>, ImageBitmap>(32, 0.75f, true) {}
    private var size = 0
    private val ImageBitmap.weight
        get() = width * height * 4

    operator fun get(key: Pair<String, Int>) = synchronized(box) { box[key] }

    operator fun set(key: Pair<String, Int>, picture: ImageBitmap) =
        synchronized(box) {
            box.put(key, picture)?.let { size -= it.weight }
            size += picture.weight
            val oldest = box.entries.iterator()
            while (size > MOST && box.size > 1 && oldest.hasNext()) {
                size -= oldest.next().value.weight
                oldest.remove()
            }
        }
}

/** A picture from the Floor, no larger than it is shown. Nothing jumps when it comes: it fades in. */
@Composable
private fun Loaded(
    address: String,
    /** The longest side it is shown at, in pixels. */
    side: Int,
    waiting: @Composable () -> Unit,
    shown: @Composable (ImageBitmap) -> Unit,
) {
    val service = LocalPit.current.floor.service
    val platform = LocalPlatform.current
    val key = address to side
    val picture by
        produceState(PictureBox[key], key) {
            // The place on the page may have held another picture before.
            value = PictureBox[key]
            if (value == null)
                value =
                    try {
                        service?.picture(address)?.let { platform.picture(it, side) }?.also { PictureBox[key] = it }
                    } catch (stopped: CancellationException) {
                        throw stopped
                    } catch (_: Exception) {
                        null
                    }
        }
    Crossfade(picture, animationSpec = tween(if (platform.still) 0 else 250)) {
        if (it == null) waiting() else shown(it)
    }
}

private val gray = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

/** Someone's face, square and without color. Their first letter until they add a photo. */
@Composable
fun Photo(name: String, address: String?, size: Dp) {
    val surface = LocalSurface.current
    Box(Modifier.size(size).background(surface.ink).clipToBounds().clearAndSetSemantics {}, Alignment.Center) {
        Ink(surface.back) { OneLine(name.take(1).uppercase(), (size * 0.6f).fixed) }
        if (address != null)
            Loaded(address, with(LocalDensity.current) { size.roundToPx() }, {}) {
                Image(it, null, Modifier.size(size), contentScale = ContentScale.Crop, colorFilter = gray)
            }
    }
}

/**
 * A chart, from one edge of the block to the other and in its own colors, because green and red mean something on it.
 */
@Composable
fun Chart(
    address: String,
    name: String,
    /** A tall screenshot would push everything else off the feed. */
    tallest: Dp = Dp.Infinity,
) {
    val ink = LocalSurface.current.ink
    Box(
        Modifier.fillMaxWidth().heightIn(max = tallest).clipToBounds().clearAndSetSemantics {
            contentDescription = "A picture $name added"
        }
    ) {
        Loaded(address, 1600, { Box(Modifier.fillMaxWidth().height(230.dp).background(ink.copy(alpha = 0.12f))) }) {
            Image(it, null, Modifier.fillMaxWidth(), Alignment.TopCenter, ContentScale.FillWidth)
        }
    }
}

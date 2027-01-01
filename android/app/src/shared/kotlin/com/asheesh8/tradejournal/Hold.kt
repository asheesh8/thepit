package com.asheesh8.tradejournal

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Step

/** [surface] rises from the bottom of the page, and words take its color where it reaches them. Everything inside has to be drawn in one color. */
fun Modifier.flooded(surface: Surface, amount: () -> Float) = drawWithContent {
    val edge = size.height * (1 - amount().coerceIn(0f, 1f))
    drawRect(Look.onPaper.back)
    clipRect(bottom = edge) { this@drawWithContent.drawContent() }
    if (edge < size.height) clipRect(top = edge) {
        drawRect(surface.back, Offset(0f, edge), Size(size.width, size.height - edge))
        drawIntoCanvas { canvas ->
            canvas.saveLayer(Rect(0f, edge, size.width, size.height), Paint().apply { colorFilter = ColorFilter.tint(surface.ink) })
            this@drawWithContent.drawContent()
            canvas.restore()
        }
    }
}

const val HOLD_MILLIS = 1200L

/** Read it back, then hold. Color fills the page from the bottom while the finger is down. */
@Composable
fun HoldPage(
    phrases: List<Phrase>, largest: Float, label: String, says: String, instead: String, done: () -> Unit,
    change: ((Step) -> Unit)? = null, alwaysInstead: Boolean = false, top: @Composable ColumnScope.() -> Unit,
) {
    val still = LocalPlatform.current.still
    val feel = LocalHapticFeedback.current
    var holding by remember { mutableStateOf(false) }
    var letGo by remember { mutableStateOf(false) }
    val rise = remember { Animatable(0f) }
    LaunchedEffect(holding) {
        if (holding) feel.performHapticFeedback(HapticFeedbackType.LongPress)
        if (!still) rise.animateTo(if (holding) 1f else 0f, if (holding) tween(HOLD_MILLIS.toInt(), easing = LinearEasing) else tween(200))
    }
    fun finish() { feel.performHapticFeedback(HapticFeedbackType.LongPress); done() }
    Column(Modifier.fillMaxSize().background(Look.onMark.back)) {
        Column(Modifier.fillMaxWidth().weight(1f).flooded(Look.onMark) { rise.value }.belowClock()) {
            top()
            SentenceView(phrases, largest, Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(top = 6.dp, bottom = 8.dp), scrolls = true, change = change)
            // For anyone who can't hold.
            if (letGo || alwaysInstead) Tap(::finish, Modifier.fillMaxWidth(), align = Alignment.Center) { Short(instead, 17, Modifier.page()) }
        }
        Box(
            // The part to hold ends above the gesture bar, so a hold is never read as a swipe home.
            Modifier.fillMaxWidth().padding(bottom = bottomSpace()).heightIn(min = 76.dp).testTag("hold")
                .held(HOLD_MILLIS, { now -> if (holding && !now) letGo = true; holding = now }, ::finish)
                .clearAndSetSemantics { role = Role.Button; contentDescription = says; onClick { finish(); true } },
            Alignment.Center,
        ) { On(Look.onMark) { OneLine(if (holding) "Keep holding" else label, 30.dp.fixed) } }
    }
}

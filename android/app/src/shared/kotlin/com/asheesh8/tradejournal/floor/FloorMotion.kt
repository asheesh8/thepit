package com.asheesh8.tradejournal.floor

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import kotlin.math.floor

/** Quick to start and slow to rest. */
val Settle = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)

/** One page on its way in or out. */
class Arrival(val stop: Floor.Stop?, val still: Boolean) {
    /** 0 before it comes, 1 once it is here. Even in time, so each part can have its own pace. */
    val time = Animatable(if (stop == null || stop.here) 1f else 0f)
    val placed
        get() = Settle.transform(time.value)

    /**
     * The page before is gone before the words of the next one come, so two pages are never read through each other.
     */
    val page
        get() = (time.value / 0.3f).coerceIn(0f, 1f)

    val words
        get() = ((time.value - 0.2f) / 0.6f).coerceIn(0f, 1f)
}

val LocalArrival = compositionLocalOf { Arrival(null, true) }
/** Goes back to the page before. */
val LocalLeave = compositionLocalOf<() -> Unit> { {} }

/** Holds one page over the feed, and brings it in and out. */
@Composable
fun Arriving(stop: Floor.Stop, content: @Composable () -> Unit) {
    val floor = LocalPit.current.floor
    val platform = LocalPlatform.current
    val focus = LocalFocusManager.current
    val paper = LocalLook.current.paper
    val arrival = remember { Arrival(stop, platform.still) }
    LaunchedEffect(stop.leaving) {
        if (stop.leaving) {
            stop.panel?.let { floor.panel = it }
            arrival.time.animateTo(0f, tween(if (arrival.still) 150 else 320, easing = { it }))
            floor.path.remove(stop)
        } else {
            arrival.time.animateTo(1f, tween(if (arrival.still) 200 else 480, easing = { it }))
            stop.here = true
        }
    }
    val leave = {
        focus.clearFocus()
        stop.leaving = true
    }
    platform.Back(!stop.leaving, leave)
    CompositionLocalProvider(LocalArrival provides arrival, LocalLeave provides leave) {
        Box(Modifier.fillMaxSize().drawBehind { drawRect(paper, alpha = arrival.page) }) { content() }
    }
}

/** What was tapped: it starts where it was and goes to where it belongs. */
@Composable
fun Modifier.lead(): Modifier {
    val arrival = LocalArrival.current
    val from = arrival.stop?.from
    if (arrival.still || from == null) return settles(0.dp)
    var top by remember { mutableStateOf<Float?>(null) }
    return onGloballyPositioned { top = it.positionInRoot().y }
        .graphicsLayer {
            val here = top
            alpha = if (here == null) 0f else 1f
            if (here != null) translationY = (from - here) * (1 - arrival.placed)
        }
}

/** Everything else on a page fades in, a little below where it ends up. */
@Composable
fun Modifier.settles(by: Dp = 14.dp): Modifier {
    val arrival = LocalArrival.current
    return if (arrival.stop == null) this
    else
        graphicsLayer {
            alpha = arrival.words
            if (!arrival.still) translationY = by.toPx() * (1 - arrival.placed)
        }
}

/** What comes while the page is already open moves up into its place. */
@Composable
fun Modifier.comes(by: Dp, moves: Boolean): Modifier {
    val still = LocalPlatform.current.still
    val at = remember { Animatable(if (moves) 0f else 1f) }
    LaunchedEffect(Unit) { at.animateTo(1f, tween(if (still) 150 else 450, easing = Settle)) }
    return graphicsLayer {
        alpha = at.value.coerceAtMost(1f)
        if (!still) translationY = by.toPx() * (1 - at.value)
    }
}

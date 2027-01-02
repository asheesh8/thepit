package com.asheesh8.tradejournal.shared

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
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.profile.SentenceUnder
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Step

private const val HOLD_MILLIS = 1200L
/** The panel to hold, and the panel that takes its place once it is signed. */
val HOLD_HEIGHT = 76.dp

/**
 * Read it back, then hold. A red line is drawn across the top of the panel while the finger is down, and nothing else
 * moves.
 */
@Composable
fun HoldPage(
    phrases: List<Phrase>,
    largest: Float,
    label: String,
    says: String,
    instead: String,
    done: () -> Unit,
    change: ((Step) -> Unit)? = null,
    alwaysInstead: Boolean = false,
    /** One small line over the sentence, when there is room for both. */
    above: (@Composable () -> Unit)? = null,
    top: @Composable ColumnScope.() -> Unit,
) {
    val still = LocalPlatform.current.still
    val feel = LocalHapticFeedback.current
    var holding by remember { mutableStateOf(false) }
    var letGo by remember { mutableStateOf(false) }
    val drawn = remember { Animatable(0f) }
    LaunchedEffect(holding) {
        if (holding) feel.performHapticFeedback(HapticFeedbackType.LongPress)
        if (still) drawn.snapTo(if (holding) 1f else 0f)
        else
            drawn.animateTo(
                if (holding) 1f else 0f,
                if (holding) tween(HOLD_MILLIS.toInt(), easing = LinearEasing) else tween(200),
            )
    }
    fun finish() {
        feel.performHapticFeedback(HapticFeedbackType.LongPress)
        done()
    }
    Column(Modifier.fillMaxSize().background(LocalLook.current.paper)) {
        Column(Modifier.fillMaxWidth().weight(1f).belowClock()) {
            top()
            SentenceUnder(
                above,
                phrases,
                largest,
                Modifier.weight(1f).fillMaxWidth().page(20.dp).padding(top = 6.dp, bottom = 8.dp),
                change,
            )
            // For anyone who can't hold.
            if (letGo || alwaysInstead)
                Tap({ finish() }, Modifier.fillMaxWidth(), align = Alignment.Center) {
                    Short(instead, 17, Modifier.page())
                }
        }
        On(LocalLook.current.onPanel) {
            Column(Modifier.fillMaxWidth().background(LocalSurface.current.back)) {
                Filling(LocalSurface.current.line) { drawn.value }
                Box(
                    // The part to hold ends above the gesture bar, so a hold is never read as a swipe home.
                    Modifier.fillMaxWidth()
                        .padding(bottom = bottomSpace())
                        .heightIn(min = HOLD_HEIGHT - 6.dp)
                        .testTag("hold")
                        .held(
                            HOLD_MILLIS,
                            { now ->
                                if (holding && !now) letGo = true
                                holding = now
                            },
                            { finish() },
                        )
                        .clearAndSetSemantics {
                            role = Role.Button
                            contentDescription = says
                            onClick {
                                finish()
                                true
                            }
                        },
                    Alignment.Center,
                ) {
                    OneLine(if (holding) "Keep holding" else label, 30.dp.fixed)
                }
            }
        }
    }
}

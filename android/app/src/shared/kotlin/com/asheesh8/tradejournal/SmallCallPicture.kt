package com.asheesh8.tradejournal

import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/**
 * Where a page is empty, in pixels from the top of the screen, so the small picture can stand
 * there.
 */
class CallPictureRoom {
    /** Where the words above end. Null on pages where the picture may cover anything. */
    var top by mutableStateOf<Float?>(null)

    /** Where the next words begin. */
    var bottom by mutableStateOf<Float?>(null)
}

val LocalCallPictureRoom = compositionLocalOf { CallPictureRoom() }

/** The last of the words above the empty part of a page. */
@Composable
fun Modifier.endsAboveCallPicture(): Modifier {
    val room = LocalCallPictureRoom.current
    DisposableEffect(room) { onDispose { room.top = null } }
    return onGloballyPositioned { room.top = it.positionInRoot().y + it.size.height }
}

/** The first of the words below it. */
@Composable
fun Modifier.beginsBelowCallPicture(): Modifier {
    val room = LocalCallPictureRoom.current
    DisposableEffect(room) { onDispose { room.bottom = null } }
    return onGloballyPositioned { room.bottom = it.positionInRoot().y }
}

/**
 * What the small picture shows while I look at something else: a shared screen first, then a face.
 */
@Composable
fun findPictureOverApp(): CallPicture? {
    val calls = LocalPit.current.calls ?: return null
    if (!calls.isInStrip) return null
    val pictures = (calls.media as? ShownMedia)?.pictures.orEmpty()
    return pictures.lastOrNull { it.isScreen } ?: pictures.firstOrNull()
}

private val gap = 8.dp
private val largestHeight = 146.dp

/** Anything lower is too small to recognize a face or a chart in. */
private val smallestHeight = 64.dp

/** How far from the bottom it stands on a page that leaves no room of its own: above the panel. */
private val aboveThePanel = 290.dp

/**
 * Whoever is on camera stays in sight while I use the app, and can be dragged out of the way. A
 * page with words that must stay readable says where it is empty. Without enough room there the
 * picture isn't shown: the strip at the top still says that I'm on a call.
 */
@Composable
fun SmallCallPicture(picture: CallPicture, room: CallPictureRoom) {
    val calls = currentCalls()
    val look = LocalLook.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val density = LocalDensity.current
        val top = room.top?.let { with(density) { it.toDp() } }
        val bottom = room.bottom?.let { with(density) { it.toDp() } } ?: (maxHeight - aboveThePanel)
        val free = if (top == null) largestHeight else bottom - top - gap * 2
        val height = minOf(largestHeight, free)
        if (height < smallestHeight) return@BoxWithConstraints
        var moved by remember { mutableStateOf(Offset.Zero) }
        val size = findSize(picture, height)
        picture.Draw(
            Modifier.align(Alignment.TopEnd)
                .padding(end = LocalMargin.current - 4.dp)
                .offset(y = bottom - gap - size.height)
                .offset { IntOffset(moved.x.roundToInt(), moved.y.roundToInt()) }
                .size(size)
                .pointerInput(Unit) { detectDragGestures { _, by -> moved += by } }
                .pointerInput(Unit) { detectTapGestures { calls.isOpen = true } }
                .border(1.dp, look.ink)
                .padding(1.dp)
                .border(3.dp, look.card)
                .padding(3.dp)
                .clearAndSetSemantics {
                    contentDescription = if (picture.isScreen) "Their screen" else "Their camera"
                    role = Role.Button
                    onClick { true.also { calls.isOpen = true } }
                }
        )
    }
}

/** A face is always upright. A screen keeps its own shape. */
private fun findSize(picture: CallPicture, height: Dp): DpSize {
    if (!picture.isScreen) return DpSize(height * (104f / 146f), height)
    val width = minOf(190.dp, height * picture.shape)
    return DpSize(width, width / picture.shape)
}

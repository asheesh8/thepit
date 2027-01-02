package com.asheesh8.tradejournal.calls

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
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalMargin
import kotlin.math.roundToInt

/** Where a page is empty, in pixels from the top of the screen, so the small picture can stand there. */
class CallPictureRoom {
    /** Where the words above end. Null on pages where the picture may cover anything. */
    var top by mutableStateOf<Float?>(null)

    /** Where the next words begin. */
    var bottom by mutableStateOf<Float?>(null)

    /** The lists on the screen, the newest last. While one page replaces another there are two. */
    val lists = mutableStateListOf<ListUnderPicture>()

    /** Where the trader put the picture. It stays there for the rest of the call. */
    var moved by mutableStateOf<Offset?>(null)
}

/** A list the picture stands over, just above whatever comes below it. */
class ListUnderPicture {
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
 * A list, which the picture may cover at its lower right corner. The list ends with [spaceUnderCallPicture], so its
 * last rows can be scrolled clear.
 */
@Composable
fun Modifier.liesUnderCallPicture(): Modifier {
    val room = LocalCallPictureRoom.current
    val list = remember { ListUnderPicture() }
    DisposableEffect(room) {
        room.lists += list
        onDispose { room.lists -= list }
    }
    return onGloballyPositioned { list.bottom = it.positionInRoot().y + it.size.height }
}

/** The empty room at the end of a list. None without a picture. */
val spaceUnderCallPicture: Dp
    @Composable get() = if (findPictureOverApp() == null) 0.dp else largestHeight + gap

/** What the small picture shows while I look at something else: a shared screen first, then a face. */
@Composable
fun findPictureOverApp(): CallPicture? {
    val calls = LocalPit.current.calls ?: return null
    if (!calls.isInStrip) return null
    val pictures = (calls.media as? ShownMedia)?.pictures.orEmpty()
    return pictures.lastOrNull { it.isScreen } ?: pictures.firstOrNull()
}

private val gap = 8.dp
private val largestHeight = 84.dp

/** Anything lower is too small to recognize a face or a chart in. */
private val smallestHeight = 64.dp

/** How far from the bottom it stands on a page that leaves no room of its own: above the panel. */
private val aboveThePanel = 290.dp

/**
 * Whoever is on camera stays in sight while I use the app, and can be dragged out of the way. A page with words that
 * must stay readable says where it is empty. Without enough room there the picture isn't shown: the strip at the top
 * still says that I'm on a call.
 */
@Composable
fun SmallCallPicture(picture: CallPicture, room: CallPictureRoom) {
    val calls = currentCalls()
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val density = LocalDensity.current
        val screen = Size(constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val rightEdge = with(density) { (maxWidth - LocalMargin.current + 4.dp).toPx() }
        val place = with(density) { findPlace(picture, room, screen, rightEdge) } ?: return@BoxWithConstraints
        val latest by rememberUpdatedState(place)
        val size = with(density) { place.size.toDpSize() }
        picture.Draw(
            Modifier.offset { IntOffset(place.left.roundToInt(), place.top.roundToInt()) }
                .size(size)
                .pointerInput(screen) {
                    detectDragGestures { _, by ->
                        room.moved = latest.translate(by).keepInside(screen)
                    }
                }
                .pointerInput(Unit) { detectTapGestures { calls.isOpen = true } }
                .smallFrame()
                .clearAndSetSemantics {
                    contentDescription = if (picture.isScreen) "Their screen" else "Their camera"
                    role = Role.Button
                    onClick { true.also { calls.isOpen = true } }
                }
        )
    }
}

@Composable
private fun Modifier.smallFrame(): Modifier {
    val look = LocalLook.current
    return border(1.dp, look.ink).padding(1.dp).border(3.dp, look.card).padding(3.dp)
}

/** Where the trader put it, or where the page has room. Null when there is too little. */
private fun Density.findPlace(
    picture: CallPicture,
    room: CallPictureRoom,
    screen: Size,
    rightEdge: Float,
): Rect? {
    val moved = room.moved
    if (moved != null) return Rect(moved, findSize(picture, largestHeight).toSize())
    val listEnd = room.lists.lastOrNull()?.bottom
    val wordsEnd = room.top.takeIf { listEnd == null }
    val bottom = listEnd ?: room.bottom ?: (screen.height - aboveThePanel.toPx())
    val free = if (wordsEnd == null) largestHeight else (bottom - wordsEnd).toDp() - gap * 2
    val height = minOf(largestHeight, free)
    if (height < smallestHeight) return null
    val size = findSize(picture, height).toSize()
    return Rect(Offset(rightEdge - size.width, bottom - gap.toPx() - size.height), size)
}

private fun Rect.keepInside(screen: Size): Offset =
    Offset(
        left.coerceIn(0f, maxOf(0f, screen.width - width)),
        top.coerceIn(0f, maxOf(0f, screen.height - height)),
    )

/** A face is always upright. A screen keeps its own shape. */
private fun findSize(picture: CallPicture, height: Dp): DpSize {
    if (!picture.isScreen) return DpSize(height * (104f / 146f), height)
    val width = minOf(190.dp, height * picture.shape)
    return DpSize(width, width / picture.shape)
}

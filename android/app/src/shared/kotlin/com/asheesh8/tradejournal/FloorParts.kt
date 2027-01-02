package com.asheesh8.tradejournal

import androidx.compose.animation.Crossfade
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Stop
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.floor
import kotlin.math.max
import kotlinx.coroutines.CancellationException

// How the Floor moves, the same as on the iPhone. Nothing grows, shrinks or slides as a whole page. What was tapped
// travels to its new place at the same size, the rest fades in around it, and going back runs the same way in reverse.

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

/** The top of an open page, with the name of the page before it. */
@Composable
fun FloorTop(more: (() -> Unit)? = null, end: @Composable RowScope.() -> Unit = {}) {
    val floor = LocalPit.current.floor
    val stop = LocalArrival.current.stop
    val before = floor.path.getOrNull(floor.path.indexOfFirst { it === stop } - 1)
    Box(Modifier.settles(0.dp)) {
        BackBar(remember { before?.let { floor.name(it.page) } } ?: LocalBase.current, LocalLeave.current, more, end)
    }
}

/** The name of the page that everything was opened from. */
val LocalBase = compositionLocalOf { "Floor" }

/** The panel on the Floor. It grows or shrinks from where it was on the page before. */
@Composable
fun FloorTray(
    tabs: Boolean = true,
    /** Nothing but the tabs. */
    snug: Boolean = false,
    /** Its size changes at its own pace. */
    grows: Boolean = true,
    content: @Composable ColumnScope.() -> Unit = {},
) =
    On(LocalLook.current.onPanel) {
        val floor = LocalPit.current.floor
        val arrival = LocalArrival.current
        val surface = LocalSurface.current
        val still = LocalPlatform.current.still
        var top by remember { mutableStateOf<Float?>(null) }
        val above by animateDpAsState(if (snug) 0.dp else 12.dp, tween(if (still) 0 else 320, easing = Settle))
        Column(
            Modifier.fillMaxWidth()
                .onGloballyPositioned { at ->
                    at.positionInRoot().y.let {
                        top = it
                        if (arrival.stop?.leaving != true) floor.panel = it
                    }
                }
                .drawBehind {
                    val old = arrival.stop?.panel?.takeIf { it > 0 && !arrival.still }
                    val start = if (old == null) 0f else (old - (top ?: old)) * (1 - arrival.placed)
                    val shown = if (old == null) arrival.page else 1f
                    drawRect(surface.back, Offset(0f, start), Size(size.width, size.height - start), alpha = shown)
                    drawRect(surface.line, Offset(0f, start), Size(size.width, 1.dp.toPx()), alpha = shown)
                }
                // A tap on the panel is never a tap on what lies behind it.
                .pointerInput(Unit) {}
                .page()
                .padding(top = above, bottom = 4.dp + bottomSpace())
        ) {
            Column(
                Modifier.fillMaxWidth()
                    .settles(0.dp)
                    .then(if (grows && !still) Modifier.animateContentSize(tween(320, easing = Settle)) else Modifier),
                content = content,
            )
            if (tabs) TabBar()
        }
    }

/** A thin line between parts. */
@Composable
fun Hair(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(LocalLook.current.line))

/** Words as they were typed, on as many lines as they take. */
@Composable
fun Typed(
    text: String,
    size: Int,
    modifier: Modifier = Modifier,
    weight: FontWeight = Regular,
    lines: Int = Int.MAX_VALUE,
) =
    BasicText(
        text,
        modifier,
        style(size.sp, weight, if (weight == Regular) -0.005f else -0.01f).copy(lineHeight = 1.3.em),
        maxLines = lines,
        overflow = TextOverflow.Ellipsis,
    )

/** A box that fills from the bottom when it is on. */
@Composable
fun FillButton(
    label: String,
    on: Boolean,
    modifier: Modifier = Modifier,
    size: Int = 17,
    height: Dp = 44.dp,
    edge: Boolean = true,
    paper: Color = LocalSurface.current.back,
    /** For a box that is filled because it matters most, not because it is on. */
    chosen: Boolean = on,
    enabled: Boolean = true,
    /** Takes all the room it is given. */
    wide: Boolean = false,
    symbol: Symbol? = null,
    /** What is read aloud, when the label alone isn't enough. */
    says: String = label,
    action: () -> Unit,
) {
    val surface = LocalSurface.current
    val filled by animateFloatAsState(if (on) 1f else 0f, tween(if (LocalPlatform.current.still) 0 else 300))
    Tap(action, modifier, says = says, chosen = chosen, enabled = enabled, align = Alignment.Center) {
        @Composable
        fun face(ink: Color, isFilled: Boolean) =
            Box(Modifier.heightIn(min = height).padding(horizontal = 12.dp), Alignment.Center) {
                Ink(ink) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (symbol != null) Picture(symbol, 21.dp, isFilled)
                        if (label.isNotEmpty()) Short(label, size, weight = Bold)
                    }
                }
            }
        Box(
            (if (wide) Modifier.fillMaxWidth() else Modifier)
                .heightIn(min = height)
                .background(paper)
                .then(if (edge) Modifier.border(2.dp, surface.ink) else Modifier),
            Alignment.Center,
        ) {
            face(surface.ink, isFilled = false)
            Box(
                Modifier.matchParentSize().drawWithContent {
                    clipRect(top = this.size.height * (1 - filled)) {
                        drawRect(surface.ink)
                        this@drawWithContent.drawContent()
                    }
                },
                Alignment.Center,
            ) {
                face(paper, isFilled = true)
            }
        }
    }
}

/** Typing on the panel, as many lines as it takes. */
@Composable
fun Typing(
    label: String,
    text: String,
    limit: Int = 500,
    size: Int = 26,
    focus: Boolean = true,
    name: Boolean = false,
    modifier: Modifier = Modifier,
    set: (String) -> Unit,
) {
    val asks = remember { FocusRequester() }
    BasicTextField(
        text,
        { set(it.take(limit)) },
        modifier.fillMaxWidth().focusRequester(asks).semantics { contentDescription = label },
        textStyle = style(size.sp, Bold, -0.01f),
        maxLines = 4,
        singleLine = name,
        cursorBrush = SolidColor(LocalSurface.current.mark),
        keyboardOptions =
            KeyboardOptions(
                if (name) KeyboardCapitalization.None else KeyboardCapitalization.Sentences,
                autoCorrect = !name,
            ),
        decorationBox = { typed ->
            Column {
                Box(Modifier.fillMaxWidth().heightIn(min = 50.dp).padding(vertical = 6.dp), Alignment.CenterStart) {
                    if (text.isEmpty()) Ink(LocalInk.current.copy(alpha = FAINT)) { Short(label, size, weight = Bold) }
                    typed()
                }
                Box(Modifier.fillMaxWidth().height(2.dp).background(LocalInk.current))
            }
        },
    )
    if (focus) LaunchedEffect(Unit) { asks.requestFocus() }
}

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

/** Who, what kind of thing it is, and when. */
@Composable
fun Byline(name: String, photo: String?, at: Instant, note: String? = null, size: Dp = 40.dp) =
    Row(
        Modifier.fillMaxWidth().heightIn(min = size),
        Arrangement.spacedBy(10.dp),
        if (note == null) Alignment.CenterVertically else Alignment.Top,
    ) {
        Photo(name, photo, size)
        Column(Modifier.weight(1f)) {
            Short(name, 17, weight = Bold)
            if (note != null) Ink(LocalSurface.current.soft) { Short(note, 14) }
        }
        Ink(LocalSurface.current.soft) { Short(onTheFloor(at), 14) }
    }

/** "9:42 AM" today, "Wed" this week, "Dec 28" before that. */
@Composable
fun onTheFloor(at: Instant): String {
    val now = Clock.now.atZone(ZoneId.systemDefault())
    val then = at.atZone(ZoneId.systemDefault())
    if (now.toLocalDate() == then.toLocalDate()) return LocalPlatform.current.time(at)
    return DateTimeFormatter.ofPattern(if (Duration.between(then, now).toDays() < 6) "EEE" else "MMM d", Locale.US)
        .format(then)
}

/** "futures and forex". */
fun List<String>.listed() = if (size < 3) joinToString(" and ") else dropLast(1).joinToString(", ") + ", and " + last()

/** Asked on the panel before something that can't be taken back. */
@Composable
fun Asked(question: String, more: String?, yes: String, no: () -> Unit, enabled: Boolean = true, action: () -> Unit) {
    OneLine(question, 26.dp.fixed)
    if (more != null) Label(more, 16, Modifier.padding(top = 6.dp))
    Button(yes, Modifier.padding(top = 14.dp), enabled = enabled, onClick = action)
    Plain("Never mind", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = no)
}

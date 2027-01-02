package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.shared.BackBar
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.CHART
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalLook
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.style
import kotlin.math.floor
import kotlin.math.sqrt

/** Saying something to everyone. It is typed where it will be read: straight onto the page. */
@Composable
fun WritePage(stop: Floor.Stop) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    val platform = LocalPlatform.current
    val look = LocalLook.current
    var text by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    val asks = remember { FocusRequester() }
    val picture = stop.picture
    // A little smaller with every word, so it never jumps from one size to the next.
    val size = maxOf(20f, 30 * sqrt(60f / maxOf(60, text.length))) * minOf(LocalDensity.current.fontScale, 1.6f)
    fun post() {
        working = true
        pit.work {
            if (floor.attempt { floor.service?.post(text.trim(), picture) }) {
                floor.scope = Floor.Scope.Everyone
                leave()
                floor.arrive()
            }
            working = false
        }
    }
    Opened(
        { Box(Modifier.settles(0.dp)) { TopBar("To everyone on the Floor") { Small("Cancel", onClick = leave) } } },
        {
            FloorTray(tabs = false) {
                if (text.length > MOST - 60)
                    Label("${(MOST - text.length).of("letter")} left", 15, Modifier.padding(bottom = 8.dp))
                Row(Modifier.padding(bottom = 12.dp), Arrangement.spacedBy(20.dp)) {
                    if (picture == null)
                        Plain("Add a picture") {
                            platform.pickPicture(CHART) { new ->
                                if (new == null) floor.problem = UNREADABLE else stop.picture = new
                            }
                        }
                    else Plain("Take it off") { stop.picture = null }
                    Button(
                        if (working) "Posting" else "Post it",
                        enabled = !working && (text.isNotBlank() || picture != null),
                        onClick = ::post,
                    )
                }
            }
        },
    ) {
        Column(
            Modifier.fillMaxSize()
                .settles(0.dp)
                .clickable(remember { MutableInteractionSource() }, null, onClickLabel = null) { asks.requestFocus() }
                .verticalScroll(rememberScrollState())
                .padding(bottom = 20.dp),
            Arrangement.spacedBy(16.dp),
        ) {
            BasicTextField(
                text,
                {
                    text = it.take(MOST)
                    floor.problem = null
                },
                Modifier.fillMaxWidth().page(20.dp).heightIn(min = 76.dp).focusRequester(asks).semantics {
                    contentDescription = "What happened?"
                },
                textStyle = style(size.dp.fixed, Regular, -0.01f).copy(lineHeight = 1.15.em),
                cursorBrush = SolidColor(look.mark),
                keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences),
                decorationBox = { typed ->
                    Box {
                        if (text.isEmpty())
                            Ink(look.soft) { OneLine("What happened?", size.dp.fixed, weight = Regular) }
                        typed()
                    }
                },
            )
            val shown = remember(picture) { picture?.let { platform.picture(it, CHART) } }
            if (shown != null)
                Image(shown, "My picture", Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
        }
    }
    LaunchedEffect(Unit) { asks.requestFocus() }
}

private const val MOST = 500
const val UNREADABLE = "That picture couldn’t be read. Try another one."

/** What everyone will see, before they see it. Nothing leaves the journal without this page. */
@Composable
fun SharePage(trade: String) {
    val pit = LocalPit.current
    val floor = pit.floor
    val leave = LocalLeave.current
    var item by remember { mutableStateOf<FloorItem?>(null) }
    var missing by remember { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    val ref = FloorItem.Ref(FloorItem.Kind.Trade, trade)
    suspend fun load() {
        missing = false
        pit.sync.now()
        floor.attempt { item = floor.thread(ref)?.item }
        missing = item == null
    }
    LaunchedEffect(Unit) { load() }
    val cancel = {
        pit.show(Tab.Journal)
        pit.page = Page.OneTrade(trade)
    }
    LocalPlatform.current.Back(true, cancel)
    fun share(on: Boolean) {
        working = true
        pit.work {
            if (floor.attempt { floor.service?.share(trade, on) }) {
                floor.scope = Floor.Scope.Everyone
                if (!on) floor.drop(ref)
                leave()
                // An older trade lands far down the feed, so it opens instead, the way the others see it.
                if (on) floor.open(FloorPage.Item(ref))
                floor.arrive()
            }
            working = false
        }
    }
    val shown = item
    Opened(
        { Box(Modifier.settles(0.dp)) { BackBar("Trade", cancel) } },
        {
            FloorTray {
                if (shown != null)
                    Button(
                        if (shown.shared) "Stop sharing it" else "Share it",
                        Modifier.padding(bottom = 4.dp),
                        enabled = !working,
                    ) {
                        share(!shown.shared)
                    }
                else if (missing) Button("Try again", Modifier.padding(bottom = 4.dp)) { pit.work { load() } }
            }
        },
    ) {
        Column(
            Modifier.fillMaxSize()
                .settles(0.dp)
                .background(LocalLook.current.ground)
                .verticalScroll(rememberScrollState())
                .padding(bottom = 20.dp),
            Arrangement.spacedBy(14.dp),
        ) {
            Hair()
            if (shown != null) {
                Words(
                    listOf(
                        app(
                            if (shown.shared) "Everyone on the Floor sees this:"
                            else "Everyone on the Floor will see this:"
                        )
                    ),
                    22,
                    Modifier.page(20.dp),
                )
                FloorRow(shown, opens = false, still = true)
                Words(
                    listOf(app("They won’t see which account it was, my check-in, or my other trades.")),
                    18,
                    Modifier.page(20.dp),
                )
            } else if (missing) {
                Words(listOf(app("This trade"), mine("isn’t in my account yet.")), 50, Modifier.page(20.dp))
                Words(
                    listOf(app("It goes there when there’s a connection. Then I can share it.")),
                    22,
                    Modifier.page(20.dp),
                )
            }
        }
    }
}

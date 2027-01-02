package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.strategies.SharedStrategy
import com.asheesh8.tradejournal.floor.Asked
import com.asheesh8.tradejournal.floor.LocalLeave
import com.asheesh8.tradejournal.floor.ReportPage
import com.asheesh8.tradejournal.floor.Trouble
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Options
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Told
import kotlin.math.floor

/** Strategies other traders chose to share. Only for someone signed in. */
@Composable
fun SharedStrategiesView() {
    val pit = LocalPit.current
    var found by remember { mutableStateOf<List<SharedStrategy>?>(null) }
    var hasFailed by remember { mutableStateOf(false) }
    /** Goes up when they ask for another try. */
    var tries by remember { mutableStateOf(0) }
    LaunchedEffect(tries) {
        hasFailed = false
        val answer = pit.sync.findSharedStrategies()
        if (answer == null) hasFailed = true else found = answer
    }
    BlocksPage(
        "Shared by others",
        panel = {
            if (hasFailed) {
                Button("Try again") { tries++ }
                Gap(4)
            }
        },
    ) {
        val strategies = found.orEmpty()
        when {
            hasFailed ->
                Explained(
                    "I can’t reach ${LocalPlatform.current.appName}",
                    "Your own strategies are still here.",
                )
            strategies.isNotEmpty() ->
                Block {
                    strategies.forEachIndexed { i, shared ->
                        Detail(shared.strategy.name, "by ${shared.trader}", first = i == 0) {
                            pit.open(Page.SharedStrategy(shared.strategy.id))
                        }
                    }
                }
            found != null ->
                Explained(
                    "Nobody has shared one yet",
                    "A strategy shows up here when a trader shares it.",
                )
        }
    }
}

private enum class About {
    Reading,
    Choosing,
    Blocking,
}

/** Someone else's strategy, to read and to copy. */
@Composable
fun SharedStrategyView(id: String) {
    val pit = LocalPit.current
    var shared by remember { mutableStateOf<SharedStrategy?>(null) }
    var isGone by remember { mutableStateOf(false) }
    var about by rememberSaveable { mutableStateOf(About.Reading) }
    LaunchedEffect(id) {
        shared = pit.sync.findSharedStrategies(id)?.firstOrNull()
        isGone = shared == null
    }
    val found = shared
    val canReport = found != null && pit.floor.service?.isOpen == true
    val more = { about = if (about == About.Reading) About.Choosing else About.Reading }
    Box(Modifier.fillMaxSize()) {
        Screen(
            top = {
                Behind(more.takeIf { canReport })
                LocalPlatform.current.Back(about != About.Reading) { about = About.Reading }
                if (found != null) StrategyTitle(found.strategy.name, "by ${found.trader}")
            },
            panel = { if (found != null) SharedStrategyPanel(found, about) { about = it } },
        ) {
            Ground {
                if (found != null) SharedLines(found.strategy)
                else if (isGone)
                    Explained(
                        "I can’t open this one",
                        "It isn’t shared any more, or there’s no connection.",
                    )
            }
        }
        Trouble()
    }
}

@Composable
private fun SharedLines(strategy: Strategy) {
    Block {
        strategy.written.forEachIndexed { i, line ->
            Told(line.start, strategy.words[line].orEmpty(), first = i == 0)
        }
    }
    SideNote("This is another trader’s setup. Test it before trusting it.")
}

@Composable
private fun SharedStrategyPanel(shared: SharedStrategy, about: About, show: (About) -> Unit) {
    val pit = LocalPit.current
    val close = { show(About.Reading) }
    when (about) {
        About.Reading -> {
            Button("Copy it into mine") {
                val mine = pit.playbook.copyIntoMine(shared.strategy)
                pit.page = Page.OneStrategy(mine.id)
            }
            Gap(4)
        }
        About.Choosing ->
            Options(
                "Report it" to
                    {
                        close()
                        pit.open(Page.ReportStrategy(shared.strategy.id, shared.owner, shared.trader))
                    },
                "Block ${shared.trader}" to { show(About.Blocking) },
                close = close,
            )
        About.Blocking -> {
            val more =
                "After a block, neither of you sees what the other writes. They aren’t told. " +
                    "You both stay in the groups you share until one of you leaves."
            Asked("Block ${shared.trader}?", more, "Block ${shared.trader}", close) {
                pit.block(shared.owner)
            }
        }
    }
}

private fun Pit.block(trader: String) = work {
    if (!floor.attempt { floor.service?.block(trader, true) }) return@work
    floor.drop(trader)
    floor.loadChats()
    back()
}

/** The Floor's report page, opened from a strategy. Leaving it goes back to the strategies others share. */
@Composable
fun ReportStrategyView(page: Page.ReportStrategy) {
    val pit = LocalPit.current
    val reported = Reported("strategy", page.id.lowercase(), page.by, page.name)
    CompositionLocalProvider(LocalLeave provides pit::back) {
        Box(Modifier.fillMaxSize()) {
            ReportPage(reported)
            Trouble()
        }
    }
}

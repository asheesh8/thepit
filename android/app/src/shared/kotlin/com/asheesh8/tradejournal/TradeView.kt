package com.asheesh8.tradejournal

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.rules.Instrument
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.multiple
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.signedR

/** One trade: what it made, and whether it was in the plan. */
@Composable
fun TradeView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val trade = pit.ledger.book.trades.firstOrNull { it.id == id }
    if (trade == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    var removing by rememberSaveable { mutableStateOf(false) }
    val canShare = pit.floor.service != null
    Screen(
        top = {
            Behind(more = { removing = !removing })
            platform.Back(removing) { removing = false }
        },
        panel = {
            if (removing)
                Sure(
                    "Remove this trade?",
                    "The account’s balance goes back too, unless you typed it after this trade.",
                    { removing = false },
                ) {
                    pit.ledger.remove(trade)
                    pit.back()
                }
            else {
                BossButton(BossSubject.OneTrade(id))
                if (canShare) {
                    Button("Share it", outlined = true, symbol = Symbol.Share) {
                        pit.show(Tab.Floor)
                        pit.floor.path += Floor.Stop(FloorPage.Share(id))
                    }
                    Gap(4)
                }
            }
        },
    ) {
        Ground {
            Block {
                TradeAtAGlance(trade)
                if (trade.note.isNotEmpty()) {
                    Hair()
                    Said(trade.note)
                }
            }
            val more = if (trade.note.isEmpty()) "Note, chart and more" else "Account, chart and more"
            Block { Detail(more, first = true, symbol = Symbol.Chart) { pit.open(Page.TradeDetails(id)) } }
        }
    }
}

@Composable
private fun TradeAtAGlance(trade: Trade) =
    Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 18.dp)) {
        val time = LocalPlatform.current.time(trade.at)
        val isToday = trade.day == LocalPit.current.day
        val moment = if (isToday) time else "${trade.day.name}, $time"
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            MarketTile(trade.market)
            Column(Modifier.weight(1f)) {
                Short(trade.what, 18, weight = Bold)
                Ink(LocalSurface.current.soft) {
                    Label(listOfNotNull(Instrument.nameOf(trade.market), moment).joinToString(", "), 15)
                }
            }
        }
        Huge(trade.result.signedDollars, 100, Modifier.padding(top = 28.dp), LocalWidth.current - 4.dp)
        val fault = trade.tag?.let { " I ${it.label}." }.orEmpty()
        Ink(if (trade.inPlan) LocalSurface.current.ink else LocalSurface.current.mark) {
            Label(
                if (trade.inPlan) "In my plan." else "Not in my plan.$fault",
                20,
                Modifier.padding(top = 20.dp),
                weight = Bold,
            )
        }
    }

/** The rest of what is known about a trade, and where its note and its chart are added. */
@Composable
fun TradeDetailsView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val trade = pit.ledger.book.trades.firstOrNull { it.id == id }
    if (trade == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    /** The note while it is being written. */
    var draft by rememberSaveable { mutableStateOf<String?>(null) }
    var chartFailed by remember { mutableStateOf(false) }
    var chartsPicked by remember { mutableStateOf(0) }
    val hasChart = trade.hasChart == true
    fun keepNote() {
        pit.ledger.writeNote(id, draft.orEmpty())
        draft = null
    }
    fun pickChart() =
        platform.pickPicture(CHART) { picture ->
            chartFailed = !pit.ledger.keepChart(picture, id)
            chartsPicked++
        }
    Screen(
        top = {
            Behind()
            platform.Back(draft != null) { draft = null }
            Heading(trade.what)
        },
        panel = {
            draft?.let { text ->
                Line("What do you want to remember?", text, 200, done = ::keepNote) { draft = it }
                Button("Keep the note", Modifier.padding(top = 12.dp, bottom = 4.dp), onClick = ::keepNote)
            }
        },
    ) {
        Ground {
            Block {
                if (trade.note.isEmpty()) Detail("Note", "Add", first = true) { draft = "" }
                else Told("Note", trade.note, first = true, weight = Medium) { draft = trade.note }
                Detail("Chart", if (hasChart) "Change" else "Add a picture", open = ::pickChart)
                val chart =
                    remember(id, hasChart, chartsPicked) {
                        if (hasChart) pit.ledger.chartFile(id)?.let(platform::picture) else null
                    }
                if (chart != null)
                    Image(
                        chart,
                        "The chart for this trade",
                        Modifier.fillMaxWidth(),
                        contentScale = ContentScale.FillWidth,
                    )
                if (chartFailed) {
                    Hair()
                    Said("That picture couldn’t be saved. Try another one.")
                }
            }
            Block {
                if (pit.playbook.book.strategies.isNotEmpty()) StrategyOfTrade(trade)
                val isFirst = pit.playbook.book.strategies.isEmpty()
                Detail("Entry, exit and risk", trade.pricesSaid, first = isFirst) { pit.open(Page.TradePrices(id)) }
            }
            val hasAccounts = pit.ledger.book.accounts.isNotEmpty()
            val answers =
                listOfNotNull(
                    trade.handled?.let { "Once in, I" to it.label },
                    trade.want?.let { "Then I wanted" to it.label },
                )
            if (hasAccounts || answers.isNotEmpty())
                Block {
                    if (hasAccounts) {
                        val account = pit.ledger.account(trade.account)?.name ?: "None"
                        Detail("Account", account, first = true) { pit.open(Page.AccountOfTrade(id)) }
                    }
                    answers.forEachIndexed { i, (name, answer) ->
                        Detail(name, answer, first = i == 0 && !hasAccounts, open = null)
                    }
                }
        }
    }
}

@Composable
private fun StrategyOfTrade(trade: Trade) {
    val pit = LocalPit.current
    val strategy = pit.playbook.findStrategy(trade.strategy)
    Detail("Strategy", strategy?.name ?: "None of mine", first = true) { pit.open(Page.LinkTrade(trade.id)) }
}

/** "in at 21,450.25, −1R", or whichever half there is. */
private val Trade.pricesSaid: String
    get() = listOfNotNull(details?.prices, multiple?.signedR).joinToString(", ").ifEmpty { "Add" }

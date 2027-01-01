package com.asheesh8.tradejournal

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Handled
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.said
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.waitingFor
import kotlin.math.floor
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class Ask { kind, amount, market, plan, tag, handled, want }
private enum class Choosing { market, other, account }

@Serializable
private data class Logged(
    val path: List<Ask>, val kind: Kind?, val side: Side, val account: String?, val digits: String = "", val market: String? = null, val inPlan: Boolean? = null,
    val tag: Tag? = null, val handled: Handled? = null, val choosing: Choosing = Choosing.market, val typed: String = "",
) {
    val step get() = path.last()
    val amount get() = digits.toIntOrNull() ?: 0
    fun go(next: Ask) = copy(path = path + next, choosing = Choosing.market)
    fun back() = if (choosing != Choosing.market) copy(choosing = Choosing.market) else copy(path = path.dropLast(1))

    val sentence: List<Phrase>
        get() {
            var words = when (kind) {
                null -> return listOf(app("I"), blank)
                Kind.even -> listOf(app("I"), mine("broke even"))
                else -> listOf(app(if (kind == Kind.lost) "I lost" else "I made"), if (amount > 0) mine(amount.dollars) else blank)
            }
            if (step == Ask.amount) return words
            if (step == Ask.market) return words + blank
            words = words + mine("${side.name} ${market ?: ""}.") + app("It was")
            if (step == Ask.plan) return words + blank
            words = words + plan(inPlan == true)
            if (step == Ask.tag) return words + app("I") + blank
            if (step == Ask.handled) return words + app("Once in, I") + blank
            tag?.let { words = words + app("I") + mine("${it.label}.") }
            handled?.let { words = words + app("Once in, I") + mine("${it.label}.") }
            return words + app("Now I want") + blank
        }
}

/** Logging a trade is finishing a sentence. After a loss it takes about ten seconds. */
@Composable
fun LogView(kind: Kind?) {
    val pit = LocalPit.current
    val feel = LocalHapticFeedback.current
    var at by rememberDraft(Logged.serializer()) {
        Logged(
            listOf(when (kind) { null -> Ask.kind; Kind.even -> Ask.market; else -> Ask.amount }), kind, pit.ledger.book.trades.lastOrNull()?.side ?: Side.long,
            pit.checkIn.account?.let { pit.ledger.accountNamed(it.name)?.id } ?: pit.ledger.book.accounts.firstOrNull()?.id,
        )
    }
    fun set(next: Logged) { feel.performHapticFeedback(HapticFeedbackType.TextHandleMove); at = next }
    fun save(want: Want?) {
        val result = when (at.kind) { Kind.lost -> -at.amount; Kind.made -> at.amount; else -> 0 }
        pit.ledger.add(
            Trade(day = pit.day, result = result, side = at.side, market = at.market ?: "", account = at.account, inPlan = at.inPlan ?: true, tag = at.tag, handled = at.handled, want = want),
            if (pit.checkIn.signedAt == null) null else pit.checkIn.promise,
        )
        pit.show(Tab.today)
    }
    fun next(now: Logged) { if (now.kind == Kind.lost) set(now.go(Ask.want)) else { at = now; save(null) } }
    fun useTyped() { val name = at.typed.trim().uppercase(); if (name.isNotEmpty()) set(at.copy(market = name).go(Ask.plan)) }

    val largest = when (at.step) { Ask.kind -> 124; Ask.amount -> 112; Ask.market -> 84; Ask.plan -> 72; else -> 56 }
    Asking(pit.day.name, at.sentence, largest, pit::back, if (at.path.size > 1 || at.choosing != Choosing.market) ({ at = at.back() }) else null,
        at.path.size to (if (at.path.first() == Ask.kind) 1 else 0) + when (at.kind) { Kind.even -> 3; Kind.made -> 4; else -> 5 }) {
        when (at.step) {
            Ask.kind -> Tray("How did it go?") { for (option in Kind.entries) Answer(option.label, 46, 76) { set(at.copy(kind = option).go(if (option == Kind.even) Ask.market else Ask.amount)) } }
            Ask.amount -> Tray {
                Keypad(at.digits) { at = at.copy(digits = it) }
                Main(if (at.amount > 0) "I ${if (at.kind == Kind.lost) "lost" else "made"} ${at.amount.dollars}" else "How much?", Modifier.padding(vertical = 8.dp), at.amount > 0) { set(at.go(Ask.market)) }
            }
            Ask.market -> when (at.choosing) {
                Choosing.market -> Tray("Which way, and on what?") {
                    Row(Modifier.fillMaxWidth()) {
                        for (option in Side.entries) Tap({ at = at.copy(side = option) }, Modifier.weight(1f).heightIn(min = 66.dp), chosen = at.side == option) {
                            Column(Modifier.width(IntrinsicSize.Max).alpha(if (at.side == option) 1f else 0.8f)) {
                                OneLine(option.name, 44.dp.fixed)
                                Box(Modifier.fillMaxWidth().height(5.dp).background(if (at.side == option) LocalSurface.current.mark else Color.Transparent))
                            }
                        }
                    }
                    Rule(Modifier.padding(top = 6.dp))
                    val markets = (pit.ledger.book.trades.reversed().map { it.market }.filter { it.isNotEmpty() } + Trade.markets).distinct().take(5)
                    Pairs(markets + "Other") { name, modifier ->
                        Answer(name, 40, 62, modifier) { if (name == "Other") at = at.copy(choosing = Choosing.other) else set(at.copy(market = name).go(Ask.plan)) }
                    }
                    pit.ledger.account(at.account)?.let {
                        Choice("On ${it.name}") { at = at.copy(choosing = Choosing.account) }
                    }
                }
                Choosing.other -> Tray("Which market?") {
                    Line("Symbol", at.typed, 8, capitals = KeyboardCapitalization.Characters, done = ::useTyped) { at = at.copy(typed = it) }
                    Main("Use ${at.typed.trim().uppercase().ifEmpty { "it" }}", Modifier.padding(vertical = 12.dp), at.typed.isNotBlank(), ::useTyped)
                }
                Choosing.account -> Tray("Which account?") {
                    Many(300) {
                        for (option in pit.ledger.book.accounts) Answer(option.name, 30, 58) { at = at.copy(account = option.id, choosing = Choosing.market) }
                        Answer("None of them", 30, 58) { at = at.copy(account = null, choosing = Choosing.market) }
                    }
                }
            }
            Ask.plan -> Tray("Was that trade in your plan?" + if (pit.checkIn.signedAt == null) "" else pit.checkIn.waitingFor?.let { "\nYou were waiting for $it." } ?: "\nYou said no trade today.") {
                Answer("in my plan", 46, 84) { set(at.copy(inPlan = true, tag = null).go(Ask.handled)) }
                Answer("not in my plan", 46, 84) { set(at.copy(inPlan = false, handled = null).go(Ask.tag)) }
            }
            Ask.tag -> Tray("What happened?") { for (option in Tag.entries) Answer(option.label, 33, 55) { next(at.copy(tag = option)) } }
            Ask.handled -> Tray("Once you were in, what did you do?") { for (option in Handled.entries) Answer(option.label, 38, 66) { next(at.copy(handled = option)) } }
            Ask.want -> Tray("What do you want right now?") { for (option in Want.entries) Answer(option.label, 46, 84) { save(option) } }
        }
    }
}

/** One trade: what it came to, whether it was in the plan, and what was written down about it. */
@Composable
fun TradeView(id: String) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val trade = pit.ledger.book.trades.firstOrNull { it.id == id }
    if (trade == null) { LaunchedEffect(Unit) { pit.back() }; return }
    var note by rememberSaveable { mutableStateOf<String?>(null) }
    var removing by rememberSaveable { mutableStateOf(false) }
    var more by rememberSaveable { mutableStateOf(false) }
    var chartFailed by remember { mutableStateOf(false) }
    var charts by remember { mutableStateOf(0) }
    val write = { more = false; note = trade.note }
    val pick = { more = false; platform.pickPicture(CHART) { picture -> chartFailed = !pit.ledger.keepChart(picture, id); charts++ } }
    fun keep() {
        val text = (note ?: "").trim()
        pit.ledger.change { book -> book.copy(trades = book.trades.map { if (it.id == id) it.copy(note = text) else it }) }
        note = null
    }
    Screen({
        Behind({ more = !more; note = null; removing = false })
        platform.Back(more || removing || note != null) { more = false; removing = false; note = null }
    }, {
        val text = note
        if (removing) Sure("Remove this trade?", "The account’s balance goes back too, unless you typed it after this trade.", { removing = false }) { pit.ledger.remove(trade); pit.back() }
        else if (text != null) {
            Line("What do you want to remember?", text, 200, done = ::keep) { note = it }
            Button("Keep the note", Modifier.padding(top = 12.dp, bottom = 4.dp), onClick = ::keep)
        } else if (more) Options(
            (if (trade.note.isEmpty()) "Add a note" else "Change the note") to write, (if (trade.hasChart == true) "Choose another chart" else "Add a chart") to pick,
            "Remove this trade" to { more = false; removing = true }, close = { more = false },
        )
        // The Floor needs a server, so without one it isn't offered.
        else if (pit.floor.home != null) { Button("Share it") { pit.show(Tab.floor); pit.floor.path += Floor.Stop(FloorPage.Share(id)) }; Gap(4) }
    }) {
        Ground {
            Block(marked = !trade.inPlan) {
                Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 16.dp)) {
                    Ends {
                        Short("${trade.side.name.replaceFirstChar(Char::uppercase)} ${trade.market}", 17, weight = Bold)
                        Ink(LocalSurface.current.soft) { Short("${trade.day.name}, ${platform.time(trade.at)}", 15) }
                    }
                    Huge(trade.result.signedDollars, 84, Modifier.padding(top = 20.dp), LocalWidth.current - 4.dp)
                }
                val last = trade.want?.let { Fact("Then I wanted", it.label) } ?: trade.handled?.let { Fact("Once in, I", it.label) }
                Facts(*listOfNotNull(Fact("In the plan?", if (trade.inPlan) "Yes" else trade.tag?.let { "No, ${it.reason}" } ?: "No", 1.1f, warns = !trade.inPlan), last).toTypedArray())
                if (trade.want != null && trade.handled != null) Told("Once in, I", trade.handled!!.label)
                if (trade.note.isNotEmpty() && note == null) { Hair(); Said(trade.note) }
            }
            val account = pit.ledger.account(trade.account)
            Block {
                if (trade.note.isEmpty()) Detail("Note", "Add", first = true, open = write)
                if (account != null) Detail("Account", account.name, first = trade.note.isNotEmpty()) { pit.open(Page.OneAccount(account.id)) }
                Detail("Chart", if (trade.hasChart == true) "Change" else "Add a picture", first = trade.note.isNotEmpty() && account == null, open = pick)
                val chart = remember(id, trade.hasChart, charts) { if (trade.hasChart == true) pit.ledger.chartFile(id)?.let(platform::picture) else null }
                if (chart != null) Image(chart, "The chart for this trade", Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
                if (chartFailed) { Hair(); Said("That picture couldn’t be saved. Try another one.") }
            }
        }
    }
}

/** The longest side of a chart that is kept. */
const val CHART = 1600

/** Asked before anything is thrown away. */
@Composable
fun Sure(question: String, more: String? = null, no: () -> Unit, yes: () -> Unit) {
    OneLine(question, 30.dp.fixed)
    if (more != null) Label(more, 16, Modifier.padding(top = 6.dp))
    Main("Remove it", Modifier.padding(top = 14.dp), onClick = yes)
    Plain("Keep it", Modifier.fillMaxWidth(), align = Alignment.Center, onClick = no)
}

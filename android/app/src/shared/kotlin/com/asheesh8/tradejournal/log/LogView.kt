package com.asheesh8.tradejournal.log

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.checkin.Choice
import com.asheesh8.tradejournal.navigation.Kind
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.Handled
import com.asheesh8.tradejournal.rules.Instrument
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Trade
import com.asheesh8.tradejournal.rules.Want
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.sentence
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.MarketTile
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Pairs
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Rule
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class Ask {
    Kind,
    Amount,
    Market,
    Plan,
    Tag,
    Handled,
    Want,
}

private enum class Choosing {
    Market,
    Other,
    Typed,
    Account,
}

@Serializable
private data class Logged(
    val path: List<Ask>,
    val kind: Kind?,
    val side: Side,
    val account: String?,
    val digits: String = "",
    val market: String? = null,
    val inPlan: Boolean? = null,
    val tag: Tag? = null,
    val handled: Handled? = null,
    val choosing: Choosing = Choosing.Market,
    val typed: String = "",
) {
    val step
        get() = path.last()

    val amount
        get() = digits.toIntOrNull() ?: 0

    fun go(next: Ask) = copy(path = path + next, choosing = Choosing.Market)

    fun back() = if (choosing != Choosing.Market) copy(choosing = Choosing.Market) else copy(path = path.dropLast(1))

    val sentence: List<Phrase>
        get() {
            var words =
                when (kind) {
                    null -> return listOf(app("I"), blank)
                    Kind.Even -> listOf(app("I"), mine("broke even"))
                    else ->
                        listOf(
                            app(if (kind == Kind.Lost) "I lost" else "I made"),
                            if (amount > 0) mine(amount.dollars) else blank,
                        )
                }
            if (step == Ask.Amount) return words
            if (step == Ask.Market) return words + blank
            words = words + mine("${side.label} ${market ?: ""}.") + app("It was")
            if (step == Ask.Plan) return words + blank
            words = words + plan(inPlan == true)
            if (step == Ask.Tag) return words + app("I") + blank
            if (step == Ask.Handled) return words + app("Once in, I") + blank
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
    var at by
        rememberDraft(Logged.serializer()) {
            Logged(
                listOf(
                    when (kind) {
                        null -> Ask.Kind
                        Kind.Even -> Ask.Market
                        else -> Ask.Amount
                    }
                ),
                kind,
                pit.ledger.book.trades.lastOrNull()?.side ?: Side.Long,
                pit.checkIn.account?.let { pit.ledger.accountNamed(it.name)?.id }
                    ?: pit.ledger.book.accounts.firstOrNull()?.id,
            )
        }
    fun set(next: Logged) {
        feel.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        at = next
    }
    fun save(want: Want?) {
        val result =
            when (at.kind) {
                Kind.Lost -> -at.amount
                Kind.Made -> at.amount
                else -> 0
            }
        // Waiting for a strategy and trading the plan is a trade of that strategy.
        val own = pit.checkIn.own?.takeIf { at.inPlan == true && pit.checkIn.signedAt != null }
        val strategy = pit.playbook.findStrategy(own?.id)?.id
        pit.ledger.add(
            Trade(
                day = pit.day,
                result = result,
                side = at.side,
                market = at.market ?: "",
                account = at.account,
                inPlan = at.inPlan ?: true,
                tag = at.tag,
                handled = at.handled,
                want = want,
                strategy = strategy,
            ),
            if (pit.checkIn.signedAt == null) null else pit.checkIn.promise,
        )
        pit.show(Tab.Today)
    }
    fun next(now: Logged) {
        if (now.kind == Kind.Lost) set(now.go(Ask.Want))
        else {
            at = now
            save(null)
        }
    }
    fun useTyped() {
        val name = at.typed.trim().uppercase()
        if (name.isNotEmpty()) set(at.copy(market = name).go(Ask.Plan))
    }

    val largest =
        when (at.step) {
            Ask.Kind -> 124
            Ask.Amount -> 112
            Ask.Market -> 84
            Ask.Plan -> 72
            else -> 56
        }
    Asking(
        pit.day.name,
        at.sentence,
        largest,
        pit::back,
        if (at.path.size > 1 || at.choosing != Choosing.Market) ({ at = at.back() }) else null,
        at.path.size to
            (if (at.path.first() == Ask.Kind) 1 else 0) +
                when (at.kind) {
                    Kind.Even -> 3
                    Kind.Made -> 4
                    else -> 5
                },
    ) {
        when (at.step) {
            Ask.Kind ->
                Tray("How did it go?") {
                    for (option in Kind.entries) Answer(option.label, 46, 76) {
                        set(at.copy(kind = option).go(if (option == Kind.Even) Ask.Market else Ask.Amount))
                    }
                }
            Ask.Amount ->
                Tray {
                    Keypad(at.digits) { at = at.copy(digits = it) }
                    Main(
                        if (at.amount > 0) "I ${if (at.kind == Kind.Lost) "lost" else "made"} ${at.amount.dollars}"
                        else "How much?",
                        Modifier.padding(vertical = 8.dp),
                        at.amount > 0,
                    ) {
                        set(at.go(Ask.Market))
                    }
                }
            Ask.Market ->
                when (at.choosing) {
                    Choosing.Market ->
                        Tray("Which way, and on what?") {
                            Row(Modifier.fillMaxWidth()) {
                                for (option in Side.entries) Tap(
                                    { at = at.copy(side = option) },
                                    Modifier.weight(1f).heightIn(min = 66.dp),
                                    chosen = at.side == option,
                                ) {
                                    Column(
                                        Modifier.width(IntrinsicSize.Max).alpha(if (at.side == option) 1f else 0.8f)
                                    ) {
                                        OneLine(option.label, 44.dp.fixed)
                                        Box(
                                            Modifier.fillMaxWidth()
                                                .height(5.dp)
                                                .background(
                                                    if (at.side == option) LocalSurface.current.mark
                                                    else Color.Transparent
                                                )
                                        )
                                    }
                                }
                            }
                            Rule(Modifier.padding(top = 6.dp))
                            Pairs(usualMarkets(pit) + "Other") { name, modifier ->
                                if (name == "Other")
                                    Answer(name, 40, 62, modifier) { at = at.copy(choosing = Choosing.Other) }
                                else MarketAnswer(name, modifier) { set(at.copy(market = name).go(Ask.Plan)) }
                            }
                            pit.ledger.account(at.account)?.let {
                                Choice("On ${it.name}") { at = at.copy(choosing = Choosing.Account) }
                            }
                        }
                    Choosing.Other ->
                        Tray("Which market?") {
                            Many(362) {
                                for (market in
                                    Instrument.entries.map { it.micro } - usualMarkets(pit).toSet()) NamedMarket(
                                    market
                                ) {
                                    set(at.copy(market = market).go(Ask.Plan))
                                }
                                Answer("Another one", 30, 58) { at = at.copy(choosing = Choosing.Typed) }
                            }
                        }
                    Choosing.Typed ->
                        Tray("Which market?") {
                            Line(
                                "Symbol",
                                at.typed,
                                8,
                                capitals = KeyboardCapitalization.Characters,
                                done = ::useTyped,
                            ) {
                                at = at.copy(typed = it)
                            }
                            Main(
                                "Use ${at.typed.trim().uppercase().ifEmpty { "it" }}",
                                Modifier.padding(vertical = 12.dp),
                                at.typed.isNotBlank(),
                                ::useTyped,
                            )
                        }
                    Choosing.Account ->
                        Tray("Which account?") {
                            Many(300) {
                                for (option in pit.ledger.book.accounts) Answer(option.name, 30, 58) {
                                    at = at.copy(account = option.id, choosing = Choosing.Market)
                                }
                                Answer("None of them", 30, 58) {
                                    at = at.copy(account = null, choosing = Choosing.Market)
                                }
                            }
                        }
                }
            Ask.Plan ->
                Tray(
                    "Was that trade in your plan?" +
                        if (pit.checkIn.signedAt == null) ""
                        else
                            pit.checkIn.waitingFor?.let { "\nYou were waiting for $it." }
                                ?: "\nYou said no trade today."
                ) {
                    Answer("in my plan", 46, 84) { set(at.copy(inPlan = true, tag = null).go(Ask.Handled)) }
                    Answer("not in my plan", 46, 84) { set(at.copy(inPlan = false, handled = null).go(Ask.Tag)) }
                }
            Ask.Tag ->
                Tray("What happened?") {
                    for (option in Tag.entries) Answer(option.label, 33, 55) { next(at.copy(tag = option)) }
                }
            Ask.Handled ->
                Tray("Once you were in, what did you do?") {
                    for (option in Handled.entries) Answer(option.label, 38, 66) { next(at.copy(handled = option)) }
                }
            Ask.Want ->
                Tray("What do you want right now?") {
                    for (option in Want.entries) Answer(option.label, 46, 84) { save(option) }
                }
        }
    }
}

/** The five markets most likely to be the answer: the ones they traded last, then the ones most people trade. */
private fun usualMarkets(pit: Pit): List<String> {
    val traded = pit.ledger.book.trades.reversed().map { it.market }.filter { it.isNotEmpty() }
    return (traded + Trade.markets).distinct().take(5)
}

/** One of two side by side, in large letters. */
@Composable
fun MarketAnswer(market: String, modifier: Modifier, choose: () -> Unit) {
    val line = LocalSurface.current.line
    val height = (62 * LocalScale.current).dp.coerceAtLeast(48.dp)
    Tap(choose, modifier.fillMaxWidth().heightIn(min = height).underlined(line), says = market) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            MarketTile(market)
            OneLine(market, 36.dp.fixed)
        }
    }
}

/** A market by its name, for those who don't know every symbol. */
@Composable
private fun NamedMarket(market: String, choose: () -> Unit) {
    val name = Instrument.nameOf(market).orEmpty()
    val surface = LocalSurface.current
    Tap(choose, Modifier.fillMaxWidth().heightIn(min = 58.dp).underlined(surface.line), says = "$name, $market") {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            MarketTile(market)
            Column {
                Short(name, 20, weight = Bold)
                Short(market, 15)
            }
        }
    }
}

private fun Modifier.underlined(line: Color) = drawBehind {
    drawRect(line, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx()))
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

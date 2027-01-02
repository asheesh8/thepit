package com.asheesh8.tradejournal.log

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.navigation.Kind
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.Handled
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
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

internal enum class Ask {
    Kind,
    Amount,
    Market,
    Plan,
    Tag,
    Handled,
    Want,
}

internal enum class Choosing {
    Market,
    Other,
    Typed,
    Account,
}

@Serializable
internal data class Logged(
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

    val result
        get() =
            when (kind) {
                Kind.Lost -> -amount
                Kind.Made -> amount
                else -> 0
            }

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

/** What the trader can do while logging a trade. [draft] is where they are in it. */
internal class LogPages(private val pit: Pit, private val feel: HapticFeedback, draft: MutableState<Logged>) {
    var at by draft

    fun set(next: Logged) {
        feel.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        at = next
    }

    fun chooseMarket(name: String) = set(at.copy(market = name).go(Ask.Plan))

    fun useTypedMarket() {
        val name = at.typed.trim().uppercase()
        if (name.isNotEmpty()) chooseMarket(name)
    }

    /** After a loss there is one more question. */
    fun finish(now: Logged) {
        if (now.kind == Kind.Lost) return set(now.go(Ask.Want))
        at = now
        save(null)
    }

    fun save(want: Want?) {
        val isSigned = pit.checkIn.signedAt != null
        pit.ledger.add(
            Trade(
                day = pit.day,
                result = at.result,
                side = at.side,
                market = at.market ?: "",
                account = at.account,
                inPlan = at.inPlan ?: true,
                tag = at.tag,
                handled = at.handled,
                want = want,
                strategy = findStrategyOfPlan(),
            ),
            if (isSigned) pit.checkIn.promise else null,
        )
        pit.show(Tab.Today)
    }

    /** Waiting for a strategy and trading the plan is a trade of that strategy. */
    private fun findStrategyOfPlan(): String? {
        val own = pit.checkIn.own?.takeIf { at.inPlan == true && pit.checkIn.signedAt != null }
        return pit.playbook.findStrategy(own?.id)?.id
    }

    fun goBack() {
        at = at.back()
    }
}

/** With a [kind] the first question is already answered. The side and the account are the last ones used. */
private fun startLogging(pit: Pit, kind: Kind?): Logged {
    val first =
        when (kind) {
            null -> Ask.Kind
            Kind.Even -> Ask.Market
            else -> Ask.Amount
        }
    val accountOfPlan = pit.checkIn.account?.let { pit.ledger.accountNamed(it.name) }
    return Logged(
        listOf(first),
        kind,
        side = pit.ledger.book.trades.lastOrNull()?.side ?: Side.Long,
        account = (accountOfPlan ?: pit.ledger.book.accounts.firstOrNull())?.id,
    )
}

/** Logging a trade is finishing a sentence. After a loss it takes about ten seconds. */
@Composable
fun LogView(kind: Kind?) {
    val pit = LocalPit.current
    val draft = rememberDraft(Logged.serializer()) { startLogging(pit, kind) }
    val pages = LogPages(pit, LocalHapticFeedback.current, draft)
    val at = pages.at
    val back = if (at.path.size > 1 || at.choosing != Choosing.Market) pages::goBack else null
    Asking(pit.day.name, at.sentence, largestWords(at.step), pit::back, back, at.path.size to countQuestions(at)) {
        when (at.step) {
            Ask.Kind -> KindTray(pages)
            Ask.Amount -> AmountTray(pages)
            Ask.Market ->
                when (at.choosing) {
                    Choosing.Market -> SideAndMarketTray(pages)
                    Choosing.Other -> OtherMarketTray(pages)
                    Choosing.Typed -> TypedMarketTray(pages)
                    Choosing.Account -> AccountTray(pages)
                }
            Ask.Plan -> PlanTray(pages)
            Ask.Tag -> TagTray(pages)
            Ask.Handled -> HandledTray(pages)
            Ask.Want -> WantTray(pages)
        }
    }
}

/** The sentence grows with every answer, so its words start large. */
private fun largestWords(step: Ask) =
    when (step) {
        Ask.Kind -> 124
        Ask.Amount -> 112
        Ask.Market -> 84
        Ask.Plan -> 72
        else -> 56
    }

private fun countQuestions(at: Logged): Int {
    val afterTheFirst =
        when (at.kind) {
            Kind.Even -> 3
            Kind.Made -> 4
            else -> 5
        }
    return if (at.path.first() == Ask.Kind) afterTheFirst + 1 else afterTheFirst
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

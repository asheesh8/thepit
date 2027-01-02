package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.plan
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class Part {
    firm,
    plan,
    called,
    start,
    maxLoss,
    rule,
    balance,
    highest,
}

@Serializable
private data class Adding(
    val path: List<Part> = listOf(Part.firm),
    val firm: String = "",
    val plan: Plan? = null,
    val name: String = "",
    val start: Int? = null,
    val maxLoss: Int? = null,
    val rule: LimitRule? = null,
    val balance: Int? = null,
    val digits: String = "",
) {
    val part
        get() = path.last()

    val title
        get() = plan?.let { "${it.firm} ${it.name}" } ?: name.trim()

    fun go(next: Part) = copy(path = path + next, digits = "")
}

/** Adding an account, as a sentence. Topstep and Apex rules are filled in; any other firm is typed. */
@Composable
fun AddAccountView() {
    val pit = LocalPit.current
    var at by rememberDraft(Adding.serializer()) { Adding() }
    val back = if (at.path.size > 1) ({ at = at.copy(path = at.path.dropLast(1), digits = "") }) else null
    val cancel = { pit.show(Tab.accounts) }

    @Composable
    fun ask(phrases: List<Phrase>, largest: Int, tray: @Composable () -> Unit) =
        Asking("New account", phrases, largest, cancel, back, answers = tray)

    @Composable
    fun number(
        words: String,
        question: String,
        suggest: Int? = null,
        says: String = "",
        above: Int? = null,
        done: (Int) -> Unit,
    ) {
        val typed = at.digits.toIntOrNull()
        val ready = typed != null && (above == null || typed > above)
        ask(listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72) {
            Tray(if (typed != null && !ready) "It has to be at least ${(above!! + 1).balance}." else question) {
                Keypad(at.digits, minus = at.start == 0 && (at.part == Part.balance || at.part == Part.highest)) {
                    at = at.copy(digits = it)
                }
                Main(
                    if (typed == null && suggest != null) says else "That’s it",
                    Modifier.padding(vertical = 8.dp),
                    ready || typed == null && suggest != null,
                ) {
                    done(typed ?: suggest!!)
                }
            }
        }
    }

    fun save(highest: Int?) {
        val balance = at.balance!!
        val account =
            at.plan?.account(balance, highest)
                ?: PropAccount.new(at.title, at.start!!, at.maxLoss!!, at.rule!!, balance = balance, highest = highest)
        val name =
            generateSequence(1) { it + 1 }
                .map { if (it == 1) account.name else "${account.name} #$it" }
                .first { pit.ledger.accountNamed(it) == null }
        pit.ledger.change { it.copy(accounts = it.accounts + account.copy(name = name)) }
        pit.page = Page.OneAccount(account.id)
    }

    when (at.part) {
        Part.firm ->
            ask(listOf(app("It’s with"), blank), 100) {
                Tray("Which firm?") {
                    for (firm in Plan.firms) Answer(firm, 46, 76) { at = at.copy(firm = firm).go(Part.plan) }
                    Answer("another firm", 46, 76) { at = at.copy(plan = null, name = "").go(Part.called) }
                }
            }
        Part.plan ->
            ask(listOf(app("It’s a"), mine(at.firm), blank), 64) {
                Tray("Which one? Rules were read on ${at.firm}’s site on ${Plan.checked}.") {
                    Many(380) {
                        for (plan in Plan.all) if (plan.firm == at.firm)
                            Answer(plan.name, 31, 52) {
                                at =
                                    at.copy(plan = plan, start = plan.start, maxLoss = plan.maxLoss, rule = plan.rule)
                                        .go(Part.balance)
                            }
                        Answer("a different one", 31, 52) {
                            at = at.copy(plan = null, name = "${at.firm} ").go(Part.called)
                        }
                    }
                }
            }
        Part.called -> {
            val taken = pit.ledger.accountNamed(at.name.trim()) != null
            val named = at.name.isNotBlank() && !taken
            val done = { if (named) at = at.copy(name = at.name.trim()).go(Part.start) }
            ask(listOf(app("I call it"), if (at.name.isBlank()) blank else mine(at.name.trim())), 76) {
                Tray(if (taken) "You already have one called that." else "What do you call it?") {
                    Line("Firm and size", at.name, 30, capitals = KeyboardCapitalization.Words, done = done) {
                        at = at.copy(name = it)
                    }
                    Main("That’s it", Modifier.padding(vertical = 12.dp), named, done)
                }
            }
        }
        Part.start ->
            number("${at.title} started at", "The balance on its first day. Some funded accounts start at $0.") {
                at = at.copy(start = it).go(Part.maxLoss)
            }
        Part.maxLoss ->
            number("The most it can lose is", "The firm calls it maximum loss or drawdown.", above = 0) {
                at = at.copy(maxLoss = it).go(Part.rule)
            }
        Part.rule -> RuleQuestion(at.title, at.maxLoss ?: 0, cancel, back) { at = at.copy(rule = it).go(Part.balance) }
        Part.balance ->
            number(
                "${at.title} is at",
                at.plan?.note ?: "The balance the firm shows now.",
                at.start,
                "It’s new, ${(at.start ?: 0).balance}",
            ) { value ->
                at = at.copy(balance = value)
                // A limit that follows has to know how high it has been.
                if (at.rule?.follows == true && value != at.start) at = at.go(Part.highest) else save(null)
            }
        Part.highest -> {
            val top = maxOf(at.start ?: 0, at.balance ?: 0)
            val closes = at.rule == LimitRule.highestClose
            number(
                if (closes) "Its highest close was" else "The highest it’s been is",
                if (closes) "End-of-day balances only." else "Count open profit, even if you gave it back.",
                top,
                "It was ${top.balance}",
                top - 1,
            ) {
                save(it)
            }
        }
    }
}

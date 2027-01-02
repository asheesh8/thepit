package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Plan
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.plan
import com.asheesh8.tradejournal.rules.start
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class Part {
    Firm,
    Plan,
    Called,
    Start,
    MaxLoss,
    Rule,
    Balance,
    Highest,
}

@Serializable
private data class Adding(
    val path: List<Part> = listOf(Part.Firm),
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

/** What the trader can do while adding an account. [draft] is where they are in it. */
private class AddingPages(private val pit: Pit, draft: MutableState<Adding>) {
    var at by draft

    /** Null on the first page. */
    val back
        get() = if (at.path.size > 1) ::goBack else null

    private fun goBack() {
        at = at.copy(path = at.path.dropLast(1), digits = "")
    }

    fun cancel() = pit.show(Tab.Accounts)

    fun choosePlan(plan: Plan) {
        at = at.copy(plan = plan, start = plan.start, maxLoss = plan.maxLoss, rule = plan.rule).go(Part.Balance)
    }

    /** The trader types the rules themselves. [firm] is the beginning of its name. */
    fun chooseNoPlan(firm: String) {
        at = at.copy(plan = null, name = firm).go(Part.Called)
    }

    /** A limit that follows has to know how high it has been. */
    fun typeBalance(value: Int) {
        at = at.copy(balance = value)
        if (at.rule?.follows == true && value != at.start) at = at.go(Part.Highest) else save(highest = null)
    }

    fun save(highest: Int?) {
        val balance = at.balance!!
        val account =
            at.plan?.account(balance, highest)
                ?: PropAccount.new(at.title, at.start!!, at.maxLoss!!, at.rule!!, balance = balance, highest = highest)
        pit.ledger.add(account.copy(name = pit.ledger.freeName(like = account.name)))
        pit.page = Page.OneAccount(account.id)
    }
}

/** Adding an account, as a sentence. Topstep and Apex rules are filled in; any other firm is typed. */
@Composable
fun AddAccountView() {
    val pages = AddingPages(LocalPit.current, rememberDraft(Adding.serializer()) { Adding() })
    val at = pages.at
    when (at.part) {
        Part.Firm -> FirmQuestion(pages)
        Part.Plan -> PlanQuestion(pages)
        Part.Called -> NameQuestion(pages)
        Part.Start ->
            NumberQuestion(
                pages,
                "${at.title} started at",
                "The balance on its first day. Some funded accounts start at $0.",
            ) {
                pages.at = at.copy(start = it).go(Part.MaxLoss)
            }
        Part.MaxLoss ->
            NumberQuestion(
                pages,
                "The most it can lose is",
                "The firm calls it maximum loss or drawdown.",
                smallest = 1,
            ) {
                pages.at = at.copy(maxLoss = it).go(Part.Rule)
            }
        Part.Rule ->
            RuleQuestion(at.title, at.maxLoss ?: 0, pages::cancel, pages.back) {
                pages.at = at.copy(rule = it).go(Part.Balance)
            }
        Part.Balance -> {
            val question = at.plan?.note ?: "The balance the firm shows now."
            val suggestion = at.start?.let { it to "It’s new, ${it.balance}" }
            NumberQuestion(pages, "${at.title} is at", question, suggestion, done = pages::typeBalance)
        }
        Part.Highest -> HighestQuestion(pages)
    }
}

@Composable
private fun Ask(pages: AddingPages, phrases: List<Phrase>, largest: Int, tray: @Composable () -> Unit) =
    Asking("New account", phrases, largest, { pages.cancel() }, pages.back, answers = tray)

@Composable
private fun FirmQuestion(pages: AddingPages) =
    Ask(pages, listOf(app("It’s with"), blank), 100) {
        Tray("Which firm?") {
            for (firm in Plan.firms) Answer(firm, 46, 76) { pages.at = pages.at.copy(firm = firm).go(Part.Plan) }
            Answer("another firm", 46, 76) { pages.chooseNoPlan(firm = "") }
        }
    }

@Composable
private fun PlanQuestion(pages: AddingPages) {
    val firm = pages.at.firm
    Ask(pages, listOf(app("It’s a"), mine(firm), blank), 64) {
        Tray("Which one? Rules were read on $firm’s site on ${Plan.checked}.") {
            Many(380) {
                for (plan in Plan.all.filter { it.firm == firm }) Answer(plan.name, 31, 52) { pages.choosePlan(plan) }
                Answer("a different one", 31, 52) { pages.chooseNoPlan(firm = "$firm ") }
            }
        }
    }
}

@Composable
private fun NameQuestion(pages: AddingPages) {
    val typed = pages.at.name
    val name = typed.trim()
    val isTaken = LocalPit.current.ledger.accountNamed(name) != null
    val isReady = name.isNotEmpty() && !isTaken
    val done = { if (isReady) pages.at = pages.at.copy(name = name).go(Part.Start) }
    Ask(pages, listOf(app("I call it"), if (name.isEmpty()) blank else mine(name)), 76) {
        Tray(if (isTaken) "You already have one called that." else "What do you call it?") {
            Line("Firm and size", typed, 30, capitals = KeyboardCapitalization.Words, done = done) {
                pages.at = pages.at.copy(name = it)
            }
            Main("That’s it", Modifier.padding(vertical = 12.dp), isReady, done)
        }
    }
}

@Composable
private fun HighestQuestion(pages: AddingPages) {
    val at = pages.at
    val highest = maxOf(at.start ?: 0, at.balance ?: 0)
    val closes = at.rule == LimitRule.HighestClose
    NumberQuestion(
        pages,
        if (closes) "Its highest close was" else "The highest it’s been is",
        if (closes) "End-of-day balances only." else "Count open profit, even if you gave it back.",
        suggestion = highest to "It was ${highest.balance}",
        smallest = highest,
        done = pages::save,
    )
}

/** A number on the keypad. The [suggestion] is a number, and the words of the button that takes it. */
@Composable
private fun NumberQuestion(
    pages: AddingPages,
    words: String,
    question: String,
    suggestion: Pair<Int, String>? = null,
    smallest: Int? = null,
    done: (Int) -> Unit,
) {
    val at = pages.at
    val typed = at.digits.toIntOrNull()
    val isTooSmall = typed != null && smallest != null && typed < smallest
    val number = typed ?: suggestion?.first
    val label = if (typed == null && suggestion != null) suggestion.second else "That’s it"
    // An account that starts at $0 can be below it.
    val mayBeNegative = at.start == 0 && (at.part == Part.Balance || at.part == Part.Highest)
    Ask(pages, listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72) {
        Tray(if (isTooSmall) "It has to be at least ${smallest?.balance}." else question) {
            Keypad(at.digits, minus = mayBeNegative) { pages.at = pages.at.copy(digits = it) }
            Main(label, Modifier.padding(vertical = 8.dp), number != null && !isTooSmall) { number?.let(done) }
        }
    }
}

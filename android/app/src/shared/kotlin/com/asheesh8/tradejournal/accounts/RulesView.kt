package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class AccountField {
    Called,
    Rule,
    MaxLoss,
    Limit,
    Balance,
    Highest,
    Lock,
    Target,
    Daily,
}

@Serializable
private data class RuleChange(
    val editing: AccountField? = null,
    val digits: String = "",
    val name: String = "",
    /** An account known only by its room, while its rules are being told. Nothing is kept until they add up. */
    val draft: PropAccount? = null,
    val left: Int? = null,
)

/** What the trader can do with one account's rules. [draft] is the rule they are changing. */
private class RulePages(private val pit: Pit, val kept: PropAccount, draft: MutableState<RuleChange>) {
    var at by draft
    val account
        get() = at.draft ?: kept

    fun open(field: AccountField) {
        at = at.copy(editing = field, digits = "")
    }

    fun openName() {
        at = RuleChange(AccountField.Called, name = account.name)
    }

    fun cancel() {
        at = RuleChange()
    }

    fun rename() {
        val new = at.name.trim()
        if (new.isNotEmpty() && pit.ledger.accountNamed(new) == null) {
            pit.ledger.renameAccount(kept.id, new)
            pit.store.rename(kept.name, new)
        }
        at = RuleChange()
    }

    fun chooseRule(rule: LimitRule) {
        val account = account
        val highest = maxOf(account.mark, account.balance)
        val hasNoNumbers = rule != LimitRule.Unknown && account.maxLoss == 0
        if (!hasNoNumbers) return keep(account.withRule(rule, account.maxLoss, account.lock, highest))
        // Known only by its room until now, so the numbers are asked for next.
        at =
            RuleChange(
                AccountField.MaxLoss,
                draft = account.withRule(rule, 0, null, highest),
                left = account.room(pit.day),
            )
    }

    fun keep(field: AccountField, value: Int?) {
        if (at.draft != null) return tell(field, value ?: return)
        val account = account
        keep(
            when (field) {
                AccountField.MaxLoss -> if (value != null && value > 0) account.copy(maxLoss = value) else account
                AccountField.Limit -> value?.let(account::typeLimit) ?: account
                AccountField.Highest -> value?.let(account::typeHighest) ?: account
                AccountField.Lock -> account.copy(lock = value)
                AccountField.Target -> account.copy(target = value)
                AccountField.Daily -> account.copy(dailyLoss = value)
                else -> account
            }
        )
    }

    /** The most it can lose, then where it fails, then its balance unless the room left already says it. */
    private fun tell(field: AccountField, value: Int) {
        when (field) {
            AccountField.MaxLoss -> {
                if (value <= 0) return
                at = at.copy(draft = account.copy(maxLoss = value), editing = AccountField.Limit, digits = "")
            }
            AccountField.Limit -> {
                val limited = account.typeLimit(value)
                val new =
                    if (limited.rule == LimitRule.Fixed) limited.copy(start = value + limited.maxLoss) else limited
                val left = at.left
                if (left != null) return keep(new.typeRoom(left))
                at = at.copy(draft = new, editing = AccountField.Balance, digits = "")
            }
            else -> keep(account.typeBalance(value, closed = false))
        }
    }

    private fun keep(new: PropAccount) {
        pit.ledger.update(kept.id) { new }
        at = RuleChange()
    }
}

/** Every number a firm could change, and the way out. */
@Composable
fun RulesView(id: String) {
    val pit = LocalPit.current
    val kept = pit.ledger.account(id)
    if (kept == null) {
        LaunchedEffect(Unit) { pit.show(Tab.Accounts) }
        return
    }
    val draft = rememberDraft(RuleChange.serializer()) { RuleChange() }
    val pages = RulePages(pit, kept, draft)
    when (val field = pages.at.editing) {
        null -> AllRules(pages)
        AccountField.Called -> NameQuestion(pages)
        AccountField.Rule ->
            RuleQuestion(pages.account.name, pages.account.maxLoss, pages::cancel) { pages.chooseRule(it) }
        else -> NumberQuestion(pages, field)
    }
}

@Composable
private fun AllRules(pages: RulePages) {
    val account = pages.account
    Screen({
        Behind()
        Heading("Its rules")
    }) {
        Ground {
            Block {
                Setting("Name", account.name, first = true, onClick = pages::openName)
                Setting("The limit", account.rule.label) { pages.open(AccountField.Rule) }
                if (account.rule != LimitRule.Unknown) LimitSettings(pages, account)
                Setting("Profit target", account.target?.dollars ?: "none") { pages.open(AccountField.Target) }
                Setting("Firm’s daily limit", account.dailyLoss?.dollars ?: "none") { pages.open(AccountField.Daily) }
            }
        }
    }
}

@Composable
private fun LimitSettings(pages: RulePages, account: PropAccount) {
    Setting("Most it can lose", account.maxLoss.dollars) { pages.open(AccountField.MaxLoss) }
    Setting("It fails at", account.limit?.balance ?: "") { pages.open(AccountField.Limit) }
    if (!account.rule.follows) return
    val highest = if (account.rule == LimitRule.HighestClose) "Highest close" else "Highest balance"
    Setting(highest, account.mark.balance) { pages.open(AccountField.Highest) }
    Setting("The limit stops at", account.lock?.balance ?: "never") { pages.open(AccountField.Lock) }
}

@Composable
private fun NameQuestion(pages: RulePages) {
    val name = pages.at.name
    Asking("Name", listOf(app("I call it"), if (name.isEmpty()) blank else mine(name)), 76, pages::cancel) {
        Tray {
            Line("Name", name, 30, capitals = KeyboardCapitalization.Words, done = pages::rename) {
                pages.at = pages.at.copy(name = it)
            }
            Main("Keep it", Modifier.padding(vertical = 12.dp), onClick = pages::rename)
        }
    }
}

@Composable
private fun NumberQuestion(pages: RulePages, field: AccountField) {
    val account = pages.account
    val typed = pages.at.digits.toIntOrNull()
    val (words, question) = sayQuestion(field, closes = account.rule == LimitRule.HighestClose)
    val isOptional = field in listOf(AccountField.Lock, AccountField.Target, AccountField.Daily)
    // Some funded accounts start at $0, and then a balance can be below it.
    val isBalance = field in listOf(AccountField.Limit, AccountField.Highest, AccountField.Balance)
    Asking(account.name, listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72, pages::cancel) {
        Tray(question) {
            Keypad(pages.at.digits, minus = account.start == 0 && isBalance) { pages.at = pages.at.copy(digits = it) }
            Main("Keep it", Modifier.padding(top = 6.dp, bottom = if (isOptional) 0.dp else 8.dp), typed != null) {
                pages.keep(field, typed)
            }
            if (isOptional)
                Plain(
                    if (field == AccountField.Lock) "It never stops" else "There isn’t one",
                    Modifier.fillMaxWidth(),
                    align = Alignment.Center,
                ) {
                    pages.keep(field, null)
                }
        }
    }
}

/** The sentence on the page, and the help over the keypad. */
private fun sayQuestion(field: AccountField, closes: Boolean) =
    when (field) {
        AccountField.MaxLoss -> "The most it can lose is" to "The firm calls it maximum loss or drawdown."
        AccountField.Limit -> "It fails at" to "Copy the number from the firm’s dashboard."
        AccountField.Balance -> "It’s at" to "The balance the firm shows now."
        AccountField.Highest ->
            if (closes) "Its highest close was" to "End-of-day balances only."
            else "The highest it’s been is" to "Open profit counts."
        AccountField.Lock -> "The limit stops rising at" to "Often the starting balance."
        AccountField.Target -> "To pass I need" to "Profit, not balance."
        else -> "The firm stops me for the day at" to "Dollars lost in one day."
    }

/** One line of a list that can be changed. */
@Composable
private fun Setting(label: String, value: String, first: Boolean = false, onClick: () -> Unit) =
    Detail(label, value, first, open = onClick)

@Composable
fun RuleQuestion(
    name: String,
    maxLoss: Int,
    cancel: () -> Unit,
    back: (() -> Unit)? = null,
    choose: (LimitRule) -> Unit,
) =
    Asking(
        name,
        listOf(app("My"), mine(name)) +
            (if (maxLoss > 0) listOf(app("can lose"), mine("${maxLoss.dollars}."), app("The limit"))
            else listOf(app("has a limit that"))) +
            blank,
        58,
        cancel,
        back,
    ) {
        Tray("How does the limit move?") {
            for (rule in LimitRule.entries) Tap({ choose(rule) }, Modifier.fillMaxWidth().heightIn(min = 58.dp)) {
                Column {
                    OneLine(rule.label, 29.dp.fixed)
                    if (rule == LimitRule.HighestBalance) Label("even open profit, before I close the trade", 16)
                }
            }
        }
    }

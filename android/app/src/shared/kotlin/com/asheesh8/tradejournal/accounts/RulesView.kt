package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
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

/** Every number a firm could change, and the way out. */
@Composable
fun RulesView(id: String) {
    val pit = LocalPit.current
    val kept = pit.ledger.account(id)
    if (kept == null) {
        LaunchedEffect(Unit) { pit.show(Tab.Accounts) }
        return
    }
    var at by rememberDraft(RuleChange.serializer()) { RuleChange() }
    val account = at.draft ?: kept
    val cancel = { at = RuleChange() }
    fun open(field: AccountField) {
        at = at.copy(editing = field, digits = "")
    }
    fun keep(new: PropAccount) {
        pit.ledger.update(id) { new }
        at = RuleChange()
    }

    fun rename() {
        val new = at.name.trim()
        if (new.isNotEmpty() && pit.ledger.accountNamed(new) == null) {
            pit.ledger.renameAccount(id, new)
            pit.store.rename(kept.name, new)
        }
        at = RuleChange()
    }

    /** The most it can lose, then where it fails, then its balance unless the room left already says it. */
    fun tell(field: AccountField, value: Int?) {
        if (value == null) return
        when (field) {
            AccountField.MaxLoss ->
                if (value > 0)
                    at = at.copy(draft = account.copy(maxLoss = value), editing = AccountField.Limit, digits = "")
            AccountField.Limit -> {
                val new =
                    account.typeLimit(value).let {
                        if (it.rule == LimitRule.Fixed) it.copy(start = value + it.maxLoss) else it
                    }
                val left = at.left
                if (left == null) at = at.copy(draft = new, editing = AccountField.Balance, digits = "")
                else keep(new.typeRoom(left))
            }
            else -> keep(account.typeBalance(value, closed = false))
        }
    }

    fun keep(field: AccountField, value: Int?) {
        if (at.draft != null) return tell(field, value)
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

    when (val field = at.editing) {
        null -> {
            Screen({
                Behind()
                Heading("Its rules")
            }) {
                Ground {
                    Block {
                        Setting("Name", account.name, first = true) {
                            at = RuleChange(AccountField.Called, name = account.name)
                        }
                        Setting("The limit", account.rule.label) { open(AccountField.Rule) }
                        if (account.rule != LimitRule.Unknown) {
                            Setting("Most it can lose", account.maxLoss.dollars) { open(AccountField.MaxLoss) }
                            Setting("It fails at", account.limit?.balance ?: "") { open(AccountField.Limit) }
                            if (account.rule.follows) {
                                Setting(
                                    if (account.rule == LimitRule.HighestClose) "Highest close" else "Highest balance",
                                    account.mark.balance,
                                ) {
                                    open(AccountField.Highest)
                                }
                                Setting("The limit stops at", account.lock?.balance ?: "never") {
                                    open(AccountField.Lock)
                                }
                            }
                        }
                        Setting("Profit target", account.target?.dollars ?: "none") { open(AccountField.Target) }
                        Setting("Firm’s daily limit", account.dailyLoss?.dollars ?: "none") { open(AccountField.Daily) }
                    }
                }
            }
        }
        AccountField.Called ->
            Asking("Name", listOf(app("I call it"), if (at.name.isEmpty()) blank else mine(at.name)), 76, cancel) {
                Tray {
                    Line("Name", at.name, 30, capitals = KeyboardCapitalization.Words, done = ::rename) {
                        at = at.copy(name = it)
                    }
                    Main("Keep it", Modifier.padding(vertical = 12.dp), onClick = ::rename)
                }
            }
        AccountField.Rule ->
            RuleQuestion(account.name, account.maxLoss, cancel) { rule ->
                // An account known only by its room has no numbers yet.
                if (rule != LimitRule.Unknown && account.maxLoss == 0)
                    at =
                        RuleChange(
                            AccountField.MaxLoss,
                            draft = account.withRule(rule, 0, null, maxOf(account.mark, account.balance)),
                            left = account.room(pit.day),
                        )
                else keep(account.withRule(rule, account.maxLoss, account.lock, maxOf(account.mark, account.balance)))
            }
        else -> {
            val typed = at.digits.toIntOrNull()
            val closes = account.rule == LimitRule.HighestClose
            val (words, question) =
                when (field) {
                    AccountField.MaxLoss -> "The most it can lose is" to "The firm calls it maximum loss or drawdown."
                    AccountField.Limit -> "It fails at" to "Copy the number from the firm’s dashboard."
                    AccountField.Balance -> "It’s at" to "The balance the firm shows now."
                    AccountField.Highest ->
                        (if (closes) "Its highest close was" else "The highest it’s been is") to
                            (if (closes) "End-of-day balances only." else "Open profit counts.")
                    AccountField.Lock -> "The limit stops rising at" to "Often the starting balance."
                    AccountField.Target -> "To pass I need" to "Profit, not balance."
                    else -> "The firm stops me for the day at" to "Dollars lost in one day."
                }
            val optional = field == AccountField.Lock || field == AccountField.Target || field == AccountField.Daily
            Asking(account.name, listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72, cancel) {
                Tray(question) {
                    Keypad(
                        at.digits,
                        minus =
                            account.start == 0 &&
                                (field == AccountField.Limit ||
                                    field == AccountField.Highest ||
                                    field == AccountField.Balance),
                    ) {
                        at = at.copy(digits = it)
                    }
                    Main(
                        "Keep it",
                        Modifier.padding(top = 6.dp, bottom = if (optional) 0.dp else 8.dp),
                        typed != null,
                    ) {
                        keep(field, typed)
                    }
                    if (optional)
                        Plain(
                            if (field == AccountField.Lock) "It never stops" else "There isn’t one",
                            Modifier.fillMaxWidth(),
                            align = Alignment.Center,
                        ) {
                            keep(field, null)
                        }
                }
            }
        }
    }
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

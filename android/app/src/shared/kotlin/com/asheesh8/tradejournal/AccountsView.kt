package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import kotlinx.serialization.Serializable

/** Color rises in each account as its room runs out. */
@Composable
fun AccountsView() {
    val pit = LocalPit.current
    val accounts = pit.ledger.book.accounts
    Screen({ TopBar("Accounts") { Small("Fees and payouts") { pit.page = Page.MoneyList } } }, {
        Shout("Add an account", if (accounts.isEmpty()) 44 else 28) { pit.page = Page.AddAccount }
        Rule(faint = true)
    }) {
        if (accounts.isEmpty()) Scrolling(22) {
            Words(listOf(app("I haven’t"), mine("added an account"), app("yet.")), 72)
            Words(listOf(app("Add one and I’ll say how many dollars are left before it fails.")), 26)
        } else BoxWithConstraints(Modifier.fillMaxSize()) {
            val each = maxOf(176.dp, maxHeight / accounts.size)
            Column(Modifier.verticalScroll(rememberScrollState())) {
                for (account in accounts) Tap({ pit.page = Page.OneAccount(account.id) }, Modifier.fillMaxWidth(), says = "${account.name}, ${account.headline(pit.day)} ${account.line(pit.day)}") {
                    Band(account, pit.day, Modifier.heightIn(min = each))
                }
            }
        }
    }
}

/** How far the color has risen. It means room is gone, so an account nobody can work out stays empty and says so. */
private fun PropAccount.flood(day: TradingDay) = if (room(day) == null && !failed) 0f else used(day).toFloat()

private fun PropAccount.headline(day: TradingDay) = if (failed) "Failed" else room(day)?.dollars ?: "No idea"

private fun PropAccount.line(day: TradingDay): String {
    val limit = limit
    return when {
        limit == null && failed -> "Nothing left, by the number I typed. I don’t know its rules."
        limit == null -> if (room(day) == null) "Tell me how its limit moves and I’ll work it out." else "left, the way I typed it. I don’t know its rules."
        failed -> "It reached ${limit.balance}."
        rule == LimitRule.highestBalance && !isLocked -> "left at most. It fails at ${limit.balance} or higher."
        else -> "left. It fails at ${limit.balance}."
    }
}

/** Where the words and numbers sit on a page that fills with color, so its edge can go between them and each one stays in a single color. */
private class Clear {
    var page: LayoutCoordinates? = null
    var height by mutableStateOf(0f)
    val spans = mutableStateMapOf<String, ClosedFloatingPointRange<Float>>()

    /** How far the color rises: as far as it really has, or to the nearer side of whatever its edge would cut through. */
    fun amount(real: Float): Float {
        val edge = height * (1 - real)
        val cut = spans.values.firstOrNull { edge > it.start && edge < it.endInclusive }
        if (real <= 0f || real >= 1f || height <= 1f || cut == null) return real
        return (1 - (if (edge - cut.start < cut.endInclusive - edge) cut.start else cut.endInclusive) / height).coerceIn(0f, 1f)
    }
}

/** The page itself. Goes on the outside of [flooded]. */
private fun Modifier.measures(clear: Clear) = onGloballyPositioned {
    clear.page = it
    if (clear.height != it.size.height.toFloat()) { clear.height = it.size.height.toFloat(); clear.spans.clear() }
}

/**
 * Something the edge goes around. It is measured once, so the color stays still while the page scrolls.
 * In a big number the $ and the comma reach out of their line, so it needs more room below.
 */
@Composable
private fun Modifier.keptWhole(clear: Clear, called: String, big: Boolean = false): Modifier {
    val around = with(LocalDensity.current) { 3.dp.toPx() }
    return onGloballyPositioned {
        val page = clear.page
        if (called !in clear.spans && page != null && page.isAttached) {
            val top = page.localPositionOf(it, Offset.Zero).y
            clear.spans[called] = top - around..top + it.size.height * (if (big) 1.1f else 1f) + around
        }
    }
}

@Composable
private fun Band(account: PropAccount, day: TradingDay, modifier: Modifier) {
    val clear = remember(account, day) { Clear() }
    Column(modifier.fillMaxWidth().measures(clear).flooded(Look.onMark) { clear.amount(account.flood(day)) }.page().padding(bottom = 14.dp)) {
        Rule(faint = true)
        Short(account.name, 20, Modifier.padding(top = 12.dp).keptWhole(clear, "name"))
        Huge(account.headline(day), 88, Modifier.padding(top = 10.dp).keptWhole(clear, "number", big = true))
        Label(account.line(day), 18, Modifier.padding(top = 14.dp).keptWhole(clear, "line"))
    }
}

@Composable
fun AccountView(id: String) {
    val pit = LocalPit.current
    val account = pit.ledger.account(id)
    if (account == null) { LaunchedEffect(Unit) { pit.show(Tab.accounts) }; return }
    LocalPlatform.current.Back(true) { pit.show(Tab.accounts) }
    val room = account.room(pit.day)
    val unknown = account.rule == LimitRule.unknown
    Screen({}, {
        Main(if (unknown) "Tell me its rules" else "Update the balance", Modifier.padding(bottom = 4.dp)) { pit.page = if (unknown) Page.Rules(id) else Page.Balance(id) }
    }) {
        val clear = remember(account, pit.day) { Clear() }
        Column(Modifier.fillMaxSize().measures(clear).flooded(Look.onMark) { clear.amount(account.flood(pit.day)) }) {
            TopBar("Accounts", { pit.show(Tab.accounts) }) { Small("Change rules") { pit.page = Page.Rules(id) } }
            Scrolling(14) {
                Words(listOf(app(if (account.failed || room == null) account.name else "${account.name} has")), 38, Modifier.keptWhole(clear, "name"))
                Huge(account.headline(pit.day), modifier = Modifier.padding(vertical = 4.dp).keptWhole(clear, "number", big = true))
                if (room != null && !account.failed) Words(listOf(app(if (account.rule == LimitRule.highestBalance && !account.isLocked) "left at most." else "left before it fails.")), 38, Modifier.keptWhole(clear, "left"))
                Gap(0)
                Words(explain(account), 25, Modifier.keptWhole(clear, "why"))
                val more = account.toTarget
                if (more != null && !unknown && !account.failed) Words(if (more == 0) listOf(app("It’s at"), mine("the target.")) else listOf(app("I need"), mine(more.dollars), app("more to pass.")), 25)
                account.dailyLoss?.let { Words(listOf(app("The firm stops me at"), mine(it.dollars), app("lost in one day.")), 25) }
                account.rulesChecked?.let { Label("Rules read on the firm’s site on $it.", 15) }
            }
        }
    }
}

private fun explain(account: PropAccount): List<Phrase> {
    val limit = account.limit ?: return listOf(app("I don’t know how its limit moves, so I won’t guess. The firm’s dashboard shows it as maximum loss limit or trailing drawdown."))
    return buildList {
        addAll(listOf(app("It’s at"), mine(account.balance.balance), app("and fails at"), mine("${limit.balance}.")))
        if (account.isLocked) { add(app("That line has")); add(mine("stopped moving.")); return@buildList }
        add(app("That line"))
        if (!account.rule.follows) { add(mine("never moves.")); return@buildList }
        val lock = account.lock
        add(mine("${account.rule.label},"))
        add(app(account.mark.balance + if (lock == null) "." else ","))
        if (lock != null) { add(app("and stops rising at")); add(mine("${lock.balance}.")) }
        if (account.rule == LimitRule.highestBalance) add(app("Open profit counts, so check it after a big winner."))
    }
}

/** What the firm shows right now, or where it closed. */
@Composable
fun BalanceView(id: String) {
    val pit = LocalPit.current
    var digits by rememberSaveable { mutableStateOf("") }
    val account = pit.ledger.account(id)
    if (account == null) { LaunchedEffect(Unit) { pit.show(Tab.accounts) }; return }
    val typed = digits.toIntOrNull()
    fun save(closed: Boolean) {
        val new = typed ?: return
        // The signed check-in, or a trade today, already said what this account had. Any extra drop is from today.
        val known = pit.checkIn.signedAt != null && (account.name == pit.checkIn.account?.name || pit.ledger.trades(pit.day).any { it.account == id })
        pit.ledger.update(id) { it.typeBalance(new, closed, counts = known) }
        pit.page = Page.OneAccount(id)
    }
    Asking(account.name, listOf(app("${account.name} is at"), typed?.let { mine(it.balance) } ?: blank), 76, { pit.page = Page.OneAccount(id) }) {
        Tray("It was at ${account.balance.balance}.") {
            Keypad(digits, minus = account.start == 0) { digits = it }
            Main("It closed there", Modifier.padding(top = 6.dp), typed != null) { save(true) }
            Plain("I’m still in the session", Modifier.fillMaxWidth(), typed != null, Alignment.Center) { save(false) }
        }
    }
}

private enum class Field { called, rule, maxLoss, limit, balance, highest, lock, target, daily }

@Serializable
private data class Changing(
    val editing: Field? = null, val digits: String = "", val name: String = "", val removing: Boolean = false,
    /** An account known only by its room, while its rules are being told. Nothing is kept until they add up. */
    val draft: PropAccount? = null, val left: Int? = null,
)

/** Every number a firm could change, and the way out. */
@Composable
fun RulesView(id: String) {
    val pit = LocalPit.current
    val kept = pit.ledger.account(id)
    if (kept == null) { LaunchedEffect(Unit) { pit.show(Tab.accounts) }; return }
    var at by rememberDraft(Changing.serializer()) { Changing() }
    val account = at.draft ?: kept
    val cancel = { at = Changing() }
    fun open(field: Field) { at = at.copy(editing = field, digits = "") }
    fun keep(new: PropAccount) { pit.ledger.update(id) { new }; at = Changing() }

    fun rename() {
        val new = at.name.trim()
        if (new.isNotEmpty() && pit.ledger.accountNamed(new) == null) {
            pit.ledger.change { book ->
                book.copy(
                    accounts = book.accounts.map { if (it.id == id) it.copy(name = new) else it },
                    money = book.money.map { if (it.account == kept.name) it.copy(account = new) else it },
                    taken = book.taken?.let { if (it.account.name == kept.name) it.copy(account = it.account.copy(name = new)) else it },
                )
            }
            pit.store.rename(kept.name, new)
        }
        at = Changing()
    }

    /** The most it can lose, then where it fails, then its balance unless the room left already says it. */
    fun tell(field: Field, value: Int?) {
        if (value == null) return
        when (field) {
            Field.maxLoss -> if (value > 0) at = at.copy(draft = account.copy(maxLoss = value), editing = Field.limit, digits = "")
            Field.limit -> {
                val new = account.typeLimit(value).let { if (it.rule == LimitRule.fixed) it.copy(start = value + it.maxLoss) else it }
                val left = at.left
                if (left == null) at = at.copy(draft = new, editing = Field.balance, digits = "") else keep(new.typeRoom(left))
            }
            else -> keep(account.typeBalance(value, closed = false))
        }
    }

    fun keep(field: Field, value: Int?) {
        if (at.draft != null) return tell(field, value)
        keep(when (field) {
            Field.maxLoss -> if (value != null && value > 0) account.copy(maxLoss = value) else account
            Field.limit -> value?.let(account::typeLimit) ?: account
            Field.highest -> value?.let(account::typeHighest) ?: account
            Field.lock -> account.copy(lock = value)
            Field.target -> account.copy(target = value)
            Field.daily -> account.copy(dailyLoss = value)
            else -> account
        })
    }

    when (val field = at.editing) {
        null -> {
            LocalPlatform.current.Back(true) { if (at.removing) at = Changing() else pit.page = Page.OneAccount(id) }
            Screen({ TopBar(account.name) { Small("Done") { pit.page = Page.OneAccount(id) } } }, {
                if (at.removing) Sure("Remove ${account.name}?", "Its trades stay in the log.", cancel) {
                    pit.ledger.change { book -> book.copy(accounts = book.accounts.filter { it.id != id }) }
                    pit.show(Tab.accounts)
                } else Plain("Remove this account") { at = Changing(removing = true) }
                Rule(faint = true)
            }) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).page().padding(bottom = 20.dp)) {
                    Setting("Name", account.name) { at = Changing(Field.called, name = account.name) }
                    Setting("The limit", account.rule.label) { open(Field.rule) }
                    if (account.rule != LimitRule.unknown) {
                        Setting("Most it can lose", account.maxLoss.dollars) { open(Field.maxLoss) }
                        Setting("It fails at", account.limit?.balance ?: "") { open(Field.limit) }
                        if (account.rule.follows) {
                            Setting(if (account.rule == LimitRule.highestClose) "Highest close" else "Highest balance", account.mark.balance) { open(Field.highest) }
                            Setting("The limit stops at", account.lock?.balance ?: "never") { open(Field.lock) }
                        }
                    }
                    Setting("Profit target", account.target?.dollars ?: "none") { open(Field.target) }
                    Setting("Firm’s daily limit", account.dailyLoss?.dollars ?: "none") { open(Field.daily) }
                    Rule()
                }
            }
        }
        Field.called -> Asking("Name", listOf(app("I call it"), if (at.name.isEmpty()) blank else mine(at.name)), 76, cancel) {
            Tray {
                Line("Name", at.name, 30, capitals = KeyboardCapitalization.Words, done = ::rename) { at = at.copy(name = it) }
                Main("Keep it", Modifier.padding(vertical = 12.dp), onClick = ::rename)
            }
        }
        Field.rule -> RuleQuestion(account.name, account.maxLoss, cancel) { rule ->
            // An account known only by its room has no numbers yet.
            if (rule != LimitRule.unknown && account.maxLoss == 0)
                at = Changing(Field.maxLoss, draft = account.withRule(rule, 0, null, maxOf(account.mark, account.balance)), left = account.room(pit.day))
            else keep(account.withRule(rule, account.maxLoss, account.lock, maxOf(account.mark, account.balance)))
        }
        else -> {
            val typed = at.digits.toIntOrNull()
            val closes = account.rule == LimitRule.highestClose
            val (words, question) = when (field) {
                Field.maxLoss -> "The most it can lose is" to "The firm calls it maximum loss or drawdown."
                Field.limit -> "It fails at" to "Copy the number from the firm’s dashboard."
                Field.balance -> "It’s at" to "The balance the firm shows now."
                Field.highest -> (if (closes) "Its highest close was" else "The highest it’s been is") to (if (closes) "End-of-day balances only." else "Open profit counts.")
                Field.lock -> "The limit stops rising at" to "Often the starting balance."
                Field.target -> "To pass I need" to "Profit, not balance."
                else -> "The firm stops me for the day at" to "Dollars lost in one day."
            }
            val optional = field == Field.lock || field == Field.target || field == Field.daily
            Asking(account.name, listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72, cancel) {
                Tray(question) {
                    Keypad(at.digits, minus = account.start == 0 && (field == Field.limit || field == Field.highest || field == Field.balance)) { at = at.copy(digits = it) }
                    Main("Keep it", Modifier.padding(top = 6.dp, bottom = if (optional) 0.dp else 8.dp), typed != null) { keep(field, typed) }
                    if (optional) Plain(if (field == Field.lock) "It never stops" else "There isn’t one", Modifier.fillMaxWidth(), align = Alignment.Center) { keep(field, null) }
                }
            }
        }
    }
}

/** One line of a list that can be changed. */
@Composable
private fun Setting(label: String, value: String, onClick: () -> Unit) = Tap(onClick, Modifier.fillMaxWidth(), says = "$label, $value") {
    Column {
        Rule()
        Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(vertical = 4.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Label(label, 17)
            BasicText(value, Modifier.weight(1f), style(23.dp.fixed, Bold, -0.02f).copy(textAlign = TextAlign.End), maxLines = 2)
        }
    }
}

@Composable
fun RuleQuestion(name: String, maxLoss: Int, cancel: () -> Unit, back: (() -> Unit)? = null, choose: (LimitRule) -> Unit) = Asking(
    name, listOf(app("My"), mine(name)) + (if (maxLoss > 0) listOf(app("can lose"), mine("${maxLoss.dollars}."), app("The limit")) else listOf(app("has a limit that"))) + blank, 58, cancel, back,
) {
    Tray("How does the limit move?") {
        for (rule in LimitRule.entries) Tap({ choose(rule) }, Modifier.fillMaxWidth().heightIn(min = 58.dp)) {
            Column {
                OneLine(rule.label, 29.dp.fixed)
                if (rule == LimitRule.highestBalance) Label("even open profit, before I close the trade", 16)
            }
        }
    }
}

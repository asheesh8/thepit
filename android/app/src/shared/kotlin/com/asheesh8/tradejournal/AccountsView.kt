package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.tradesWithoutTheirAccount
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** What is left on each account before it fails. */
@Composable
fun AccountsView() {
    val pit = LocalPit.current
    val accounts = pit.ledger.book.accounts
    Screen({ TitleBar("Accounts") }, { Go("Add an account") { pit.page = Page.AddAccount } }) {
        Ground {
            if (accounts.isEmpty()) NoAccounts()
            for (account in accounts) AccountBlock(account)
            Block {
                Detail("Fees and payouts", first = true, symbol = Symbol.Receipt) { pit.open(Page.FeesAndPayouts) }
            }
            if (accounts.isNotEmpty()) TradesLeftBehind()
            val removed = pit.ledger.returnableAccount
            if (removed != null) Plain("Bring back ${removed.name}", onClick = pit.ledger::bringBackAccount)
        }
    }
}

/** Trades whose account was removed. Gone once they have another, or the trader said they have none. */
@Composable
private fun TradesLeftBehind() {
    val pit = LocalPit.current
    val count = pit.ledger.book.tradesWithoutTheirAccount.size
    if (count == 0) return
    Block {
        Detail("${count.of("trade")} from a removed account", "Move", first = true) {
            pit.open(Page.TradesWithoutAccount)
        }
    }
}

@Composable
private fun NoAccounts() = Block {
    Ink(LocalSurface.current.soft) {
        Column(Modifier.padding(14.dp).clearAndSetSemantics {}) {
            Short("Topstep 50K", 17)
            Gap(10)
            OneLine("$2,000", 46.dp.fixed, weight = Medium, tracking = -0.05f)
        }
    }
    Hair()
    Words(
        listOf(mine("No account yet."), app("Add one and I’ll say how many dollars are left before it fails.")),
        18,
        Modifier.padding(14.dp),
    )
}

@Composable
private fun AccountBlock(account: PropAccount) {
    val pit = LocalPit.current
    val open = { pit.open(Page.OneAccount(account.id)) }
    val isAmountKnown = account.failed || account.room(pit.day) != null
    val headline = account.headline(pit.day)
    val line = account.line(pit.day)
    Block {
        if (!isAmountKnown)
            Detail(
                account.nameWithoutSize,
                "Add its rules",
                first = true,
                tile = { SizeTile(account) },
                spokenName = account.name,
                open = open,
            )
        else
            Tap(open, Modifier.fillMaxWidth(), says = "${account.name}, $headline $line") {
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 14.dp)) {
                    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        SizeTile(account)
                        Box(Modifier.weight(1f)) { Short(account.nameWithoutSize, 18, weight = Bold) }
                        Chevron()
                    }
                    AmountBeside(headline, line)
                    if (account.maxLoss > 0 && !account.failed)
                        RoomBar(1 - account.used(pit.day).toFloat(), Modifier.padding(top = 16.dp, bottom = 2.dp))
                }
            }
    }
}

private fun PropAccount.headline(day: TradingDay) = if (failed) "Failed" else room(day)?.dollars ?: ""

private fun PropAccount.line(day: TradingDay): String {
    val limit = limit
    return when {
        limit == null && failed -> "nothing left, by the number I typed"
        limit == null ->
            if (room(day) == null) "I can’t say what’s left until I know how its limit moves."
            else "left, the way I typed it"
        failed -> "it reached ${limit.balance}"
        countsOpenProfit -> "left at most before it fails"
        else -> "left before it fails"
    }
}

/** A winner that is still open can move its limit, and the app can't see that. */
private val PropAccount.countsOpenProfit
    get() = rule == LimitRule.highestBalance && !isLocked

/** The number, and what it is a number of beside it, or under it when there is no room. */
@Composable
private fun AmountBeside(number: String, words: String) {
    val ruler = rememberRuler()
    // The block is a little narrower than the page.
    val room = LocalWidth.current.value - 4
    val fits = ruler.measure(number, true) * 62 + 10 + ruler.measure(words, false) * 17 <= room
    if (stacked || !fits)
        Column(Modifier.padding(top = if (stacked) 0.dp else 10.dp)) {
            OneLine(number, 62.dp.fixed, tracking = -0.055f)
            Label(words, 17, weight = Regular)
        }
    else
        Row(Modifier.padding(top = 10.dp), Arrangement.spacedBy(10.dp)) {
            Box(Modifier.alignByBaseline()) { OneLine(number, 62.dp.fixed, tracking = -0.055f) }
            Box(Modifier.weight(1f).alignByBaseline()) { Short(words, 17, weight = Regular) }
        }
}

/** One account: what is left, and the scale it is left on. */
@Composable
fun AccountView(id: String) {
    val pit = LocalPit.current
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    val isRuleUnknown = account.rule == LimitRule.unknown
    var choosing by rememberSaveable { mutableStateOf(false) }
    var removing by rememberSaveable { mutableStateOf(false) }
    Screen(
        top = {
            Behind(
                more = {
                    choosing = !choosing
                    removing = false
                }
            )
            LocalPlatform.current.Back(choosing || removing) {
                choosing = false
                removing = false
            }
            Heading(account.name)
        },
        panel = {
            when {
                removing ->
                    Sure("Remove ${account.name}?", sayWhatStays(pit.ledger.tradesOf(id)), { removing = false }) {
                        pit.ledger.removeAccount(id)
                        if (pit.sift.account == id) pit.sift = pit.sift.copy(account = null)
                        pit.back()
                    }
                choosing ->
                    Options(
                        "See its trades" to
                            {
                                pit.sift = Sift(account = id)
                                pit.part = JournalPart.Trades
                                pit.show(Tab.journal)
                            },
                        "Change its name" to { pit.open(Page.Rules(id)) },
                        "Remove this account" to
                            {
                                choosing = false
                                removing = true
                            },
                        close = { choosing = false },
                    )
                else -> {
                    if (isRuleUnknown) Button("Add its rules") { pit.open(Page.Rules(id)) }
                    else Button("Update the balance") { pit.page = Page.Balance(id) }
                    Gap(4)
                }
            }
        },
    ) {
        Ground {
            WhatIsLeft(account)
            Block {
                if (!isRuleUnknown) {
                    Detail("Balance", account.balance.balance, first = true) { pit.page = Page.Balance(id) }
                    Detail("How its limit moves") { pit.open(Page.LimitMoves(id)) }
                }
                Detail("Fees and payouts", first = isRuleUnknown) { pit.open(Page.FeesAndPayouts) }
            }
        }
    }
}

private fun Ledger.tradesOf(account: String) = book.trades.count { it.account == account }

private fun sayWhatStays(trades: Int) =
    when (trades) {
        0 -> "It has no trades."
        1 -> "Its trade stays in the journal. You can move it to another account."
        else -> "Its $trades trades stay in the journal. You can move them to another account."
    }

@Composable
private fun WhatIsLeft(account: PropAccount) {
    val day = LocalPit.current.day
    val fails = account.limit
    Block {
        Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 20.dp, bottom = 16.dp)) {
            if (account.room(day) == null && !account.failed) {
                Typed(
                    "I can’t say what’s left until I know how its limit moves. " +
                        "The firm’s dashboard shows it as maximum loss limit or trailing drawdown.",
                    18,
                )
                return@Column
            }
            Huge(account.headline(day), 116, width = LocalWidth.current - 4.dp)
            Label(account.line(day), 20, Modifier.padding(top = 14.dp), Regular)
            if (fails != null && !account.failed) {
                val passes = account.target?.let { account.start + it }?.takeIf { it > account.balance }
                AccountScale(fails, account.balance, account.mark, passes, Modifier.padding(top = 20.dp))
            }
        }
    }
}

/** How an account's limit moves, and the numbers that follow from it. */
@Composable
fun LimitMovesView(id: String) {
    val pit = LocalPit.current
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.back() }
        return
    }
    val room = account.room(pit.day) ?: 0
    val toTarget = account.toTarget?.takeIf { !account.failed }
    Screen({
        Behind()
        Heading("How its limit moves")
    }) {
        Ground {
            Block { Said(moves(account), 20) }
            val numbers =
                listOfNotNull(
                    if (account.maxLoss > room) "Room gone" to (account.maxLoss - room).dollars else null,
                    toTarget?.let { "Still to make, to pass" to if (it == 0) "Done" else it.dollars },
                    account.dailyLoss?.let { "The firm stops my day at" to it.dollars },
                )
            if (numbers.isNotEmpty())
                Block {
                    numbers.forEachIndexed { i, (name, value) -> Detail(name, value, first = i == 0, open = null) }
                }
            Block {
                Detail("Its rules", account.rulesChecked?.let { "read on $it" } ?: "typed by me", first = true) {
                    pit.open(Page.Rules(id))
                }
            }
        }
    }
}

private fun moves(account: PropAccount): String {
    val limit = account.limit ?: return ""
    if (account.isLocked) return "It has stopped moving, at ${limit.balance}."
    if (!account.rule.follows) return "It never moves. It stays at ${limit.balance}."
    val stops = account.lock?.let { ", and stops rising at ${it.balance}" } ?: ""
    return if (account.countsOpenProfit)
        "It follows the highest it’s been, ${account.mark.balance}$stops. " +
            "Open profit counts, so check it after a big winner."
    else "It follows my highest close, ${account.mark.balance}$stops."
}

/** What the firm shows right now, or where it closed. */
@Composable
fun BalanceView(id: String) {
    val pit = LocalPit.current
    var digits by rememberSaveable { mutableStateOf("") }
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.show(Tab.accounts) }
        return
    }
    val typed = digits.toIntOrNull()
    fun save(closed: Boolean) {
        val new = typed ?: return
        // The signed check-in, or a trade today, already said what this account had. Any extra drop is from today.
        val known =
            pit.checkIn.signedAt != null &&
                (account.name == pit.checkIn.account?.name || pit.ledger.trades(pit.day).any { it.account == id })
        pit.ledger.update(id) { it.typeBalance(new, closed, counts = known) }
        pit.page = Page.OneAccount(id)
    }
    Asking(
        account.name,
        listOf(app("${account.name} is at"), typed?.let { mine(it.balance) } ?: blank),
        76,
        { pit.page = Page.OneAccount(id) },
    ) {
        Tray("It was at ${account.balance.balance}.") {
            Keypad(digits, minus = account.start == 0) { digits = it }
            Main("It closed there", Modifier.padding(top = 6.dp), typed != null) { save(true) }
            Plain("I’m still in the session", Modifier.fillMaxWidth(), typed != null, Alignment.Center) { save(false) }
        }
    }
}

private enum class Field {
    called,
    rule,
    maxLoss,
    limit,
    balance,
    highest,
    lock,
    target,
    daily,
}

@Serializable
private data class Changing(
    val editing: Field? = null,
    val digits: String = "",
    val name: String = "",
    /** An account known only by its room, while its rules are being told. Nothing is kept until they add up. */
    val draft: PropAccount? = null,
    val left: Int? = null,
)

/** Every number a firm could change, and the way out. */
@Composable
fun RulesView(id: String) {
    val pit = LocalPit.current
    val kept = pit.ledger.account(id)
    if (kept == null) {
        LaunchedEffect(Unit) { pit.show(Tab.accounts) }
        return
    }
    var at by rememberDraft(Changing.serializer()) { Changing() }
    val account = at.draft ?: kept
    val cancel = { at = Changing() }
    fun open(field: Field) {
        at = at.copy(editing = field, digits = "")
    }
    fun keep(new: PropAccount) {
        pit.ledger.update(id) { new }
        at = Changing()
    }

    fun rename() {
        val new = at.name.trim()
        if (new.isNotEmpty() && pit.ledger.accountNamed(new) == null) {
            pit.ledger.renameAccount(id, new)
            pit.store.rename(kept.name, new)
        }
        at = Changing()
    }

    /** The most it can lose, then where it fails, then its balance unless the room left already says it. */
    fun tell(field: Field, value: Int?) {
        if (value == null) return
        when (field) {
            Field.maxLoss ->
                if (value > 0) at = at.copy(draft = account.copy(maxLoss = value), editing = Field.limit, digits = "")
            Field.limit -> {
                val new =
                    account.typeLimit(value).let {
                        if (it.rule == LimitRule.fixed) it.copy(start = value + it.maxLoss) else it
                    }
                val left = at.left
                if (left == null) at = at.copy(draft = new, editing = Field.balance, digits = "")
                else keep(new.typeRoom(left))
            }
            else -> keep(account.typeBalance(value, closed = false))
        }
    }

    fun keep(field: Field, value: Int?) {
        if (at.draft != null) return tell(field, value)
        keep(
            when (field) {
                Field.maxLoss -> if (value != null && value > 0) account.copy(maxLoss = value) else account
                Field.limit -> value?.let(account::typeLimit) ?: account
                Field.highest -> value?.let(account::typeHighest) ?: account
                Field.lock -> account.copy(lock = value)
                Field.target -> account.copy(target = value)
                Field.daily -> account.copy(dailyLoss = value)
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
                        Setting("Name", account.name, first = true) { at = Changing(Field.called, name = account.name) }
                        Setting("The limit", account.rule.label) { open(Field.rule) }
                        if (account.rule != LimitRule.unknown) {
                            Setting("Most it can lose", account.maxLoss.dollars) { open(Field.maxLoss) }
                            Setting("It fails at", account.limit?.balance ?: "") { open(Field.limit) }
                            if (account.rule.follows) {
                                Setting(
                                    if (account.rule == LimitRule.highestClose) "Highest close" else "Highest balance",
                                    account.mark.balance,
                                ) {
                                    open(Field.highest)
                                }
                                Setting("The limit stops at", account.lock?.balance ?: "never") { open(Field.lock) }
                            }
                        }
                        Setting("Profit target", account.target?.dollars ?: "none") { open(Field.target) }
                        Setting("Firm’s daily limit", account.dailyLoss?.dollars ?: "none") { open(Field.daily) }
                    }
                }
            }
        }
        Field.called ->
            Asking("Name", listOf(app("I call it"), if (at.name.isEmpty()) blank else mine(at.name)), 76, cancel) {
                Tray {
                    Line("Name", at.name, 30, capitals = KeyboardCapitalization.Words, done = ::rename) {
                        at = at.copy(name = it)
                    }
                    Main("Keep it", Modifier.padding(vertical = 12.dp), onClick = ::rename)
                }
            }
        Field.rule ->
            RuleQuestion(account.name, account.maxLoss, cancel) { rule ->
                // An account known only by its room has no numbers yet.
                if (rule != LimitRule.unknown && account.maxLoss == 0)
                    at =
                        Changing(
                            Field.maxLoss,
                            draft = account.withRule(rule, 0, null, maxOf(account.mark, account.balance)),
                            left = account.room(pit.day),
                        )
                else keep(account.withRule(rule, account.maxLoss, account.lock, maxOf(account.mark, account.balance)))
            }
        else -> {
            val typed = at.digits.toIntOrNull()
            val closes = account.rule == LimitRule.highestClose
            val (words, question) =
                when (field) {
                    Field.maxLoss -> "The most it can lose is" to "The firm calls it maximum loss or drawdown."
                    Field.limit -> "It fails at" to "Copy the number from the firm’s dashboard."
                    Field.balance -> "It’s at" to "The balance the firm shows now."
                    Field.highest ->
                        (if (closes) "Its highest close was" else "The highest it’s been is") to
                            (if (closes) "End-of-day balances only." else "Open profit counts.")
                    Field.lock -> "The limit stops rising at" to "Often the starting balance."
                    Field.target -> "To pass I need" to "Profit, not balance."
                    else -> "The firm stops me for the day at" to "Dollars lost in one day."
                }
            val optional = field == Field.lock || field == Field.target || field == Field.daily
            Asking(account.name, listOf(app(words), typed?.let { mine(it.balance) } ?: blank), 72, cancel) {
                Tray(question) {
                    Keypad(
                        at.digits,
                        minus =
                            account.start == 0 &&
                                (field == Field.limit || field == Field.highest || field == Field.balance),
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
                            if (field == Field.lock) "It never stops" else "There isn’t one",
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
                    if (rule == LimitRule.highestBalance) Label("even open profit, before I close the trade", 16)
                }
            }
        }
    }

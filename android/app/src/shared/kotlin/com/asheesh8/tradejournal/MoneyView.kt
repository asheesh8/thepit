package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.signedDollars

/** Fees against payouts, said plainly. */
@Composable
fun MoneyView() {
    val pit = LocalPit.current
    var removing by rememberSaveable { mutableStateOf<String?>(null) }
    val items = pit.ledger.book.money.filter { it.day.year == pit.day.year }
    fun total(kind: MoneyKind) = items.filter { it.kind == kind }.sumOf { it.amount }
    LocalPlatform.current.Back(true) { if (removing != null) removing = null else pit.show(Tab.accounts) }
    Screen({ TopBar("${pit.day.year}") { Small("Accounts") { pit.show(Tab.accounts) } } }, {
        val item = items.firstOrNull { it.id == removing }
        if (item != null) Sure("Remove this ${item.amount.dollars}?", no = { removing = null }) { pit.ledger.remove(item); removing = null }
        else Choices("I paid a fee" to { pit.page = Page.Entry(MoneyKind.fee) }, "I got paid" to { pit.page = Page.Entry(MoneyKind.payout) })
        Rule(faint = true)
    }) {
        Scrolling(10) {
            Words(listOf(app("This year I’ve paid")), 32)
            Huge(total(MoneyKind.fee).dollars, 128)
            Words(listOf(app("in fees and been paid")), 32, Modifier.padding(top = 8.dp))
            Huge(total(MoneyKind.payout).dollars, 128)
            Column(Modifier.padding(top = 14.dp)) {
                for (item in items.sortedByDescending { it.day }) Tap({ removing = item.id }, Modifier.fillMaxWidth()) {
                    Column {
                        Rule()
                        Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                            Box(Modifier.width(124.dp)) { OneLine((if (item.kind == MoneyKind.fee) -item.amount else item.amount).signedDollars, 32.dp.fixed, tracking = -0.04f, smallest = 0.5f) }
                            Label((if (item.kind == MoneyKind.fee) "Fee" else "Payout") + if (item.account.isEmpty()) "" else ", ${item.account}", 18, Modifier.weight(1f))
                            Label(item.day.short, 16)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun EntryView(kind: MoneyKind) {
    val pit = LocalPit.current
    var digits by rememberSaveable { mutableStateOf("") }
    var choosing by rememberSaveable { mutableStateOf(false) }
    val amount = digits.toIntOrNull() ?: 0
    val fee = kind == MoneyKind.fee
    val words = listOf(app(if (fee) "I paid" else "I got paid"))
    val cancel = { pit.page = Page.MoneyList }
    fun save(account: String) { pit.ledger.add(Money(kind = kind, amount = amount, account = account, day = pit.day)); cancel() }
    if (choosing) Asking("", words + listOf(mine(amount.dollars), app(if (fee) "for" else "from"), blank), 72, cancel, { choosing = false }) {
        Tray(if (fee) "What was it for?" else "Which account? Its balance goes down by ${amount.dollars}.") {
            Many(340) {
                for (account in pit.ledger.book.accounts) Answer(account.name, 31, 56) { save(account.name) }
                Answer("something else", 31, 56) { save("") }
            }
        }
    } else Asking(if (fee) "Fee" else "Payout", words + if (amount > 0) mine(amount.dollars) else blank, 108, cancel) {
        Tray {
            Keypad(digits) { digits = it }
            Main(if (amount > 0) amount.dollars else "How much?", Modifier.padding(vertical = 8.dp), amount > 0) { if (pit.ledger.book.accounts.isEmpty()) save("") else choosing = true }
        }
    }
}

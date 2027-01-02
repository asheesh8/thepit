package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Money
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Beside
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Group
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.Sure
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.stacked
import com.asheesh8.tradejournal.today.long

/** Fees against payouts, said plainly. */
@Composable
fun MoneyView() {
    val pit = LocalPit.current
    var removing by rememberSaveable { mutableStateOf<String?>(null) }
    val items = pit.ledger.book.money.filter { it.day.year == pit.day.year }.sortedByDescending { it.day }
    fun total(kind: MoneyKind) = items.filter { it.kind == kind }.sumOf { it.amount }
    Screen(
        {
            Behind()
            LocalPlatform.current.Back(removing != null) { removing = null }
            Heading("Fees and payouts")
        },
        {
            val item = items.firstOrNull { it.id == removing }
            if (item != null)
                Sure("Remove this ${item.amount.dollars}?", no = { removing = null }) {
                    pit.ledger.remove(item)
                    removing = null
                }
            else {
                Beside(
                    { Button("I paid a fee", it, outlined = true) { pit.page = Page.Entry(MoneyKind.Fee) } },
                    { Button("I got paid", it, outlined = true) { pit.page = Page.Entry(MoneyKind.Payout) } },
                )
                Gap(4)
            }
        },
    ) {
        Ground {
            Block {
                Column(Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) {
                    Ink(LocalSurface.current.soft) { Label("This year", 13) }
                    Words(
                        listOf(
                            app("I’ve paid"),
                            mine(total(MoneyKind.Fee).dollars),
                            app("and been paid"),
                            mine("${total(MoneyKind.Payout).dollars}."),
                        ),
                        25,
                        Modifier.padding(top = 2.dp),
                    )
                }
            }
            for ((month, paid) in items.groupBy { it.day.month }) {
                Group(paid.first().day.long.substringBefore(' '))
                // Tapping one only asks whether to take it out, so there is no chevron.
                Block { paid.forEachIndexed { i, item -> MoneyRow(item, i == 0) { removing = item.id } } }
            }
            if (items.isEmpty())
                Ink(LocalSurface.current.soft) {
                    Label(
                        "Write down each evaluation fee and each payout, and this page says what trading has really paid.",
                        16,
                        Modifier.padding(horizontal = 2.dp),
                    )
                }
            else
                Ink(LocalSurface.current.soft) {
                    Label("Tap one to remove it.", 15, Modifier.padding(horizontal = 2.dp))
                }
        }
    }
}

@Composable
private fun MoneyRow(item: Money, first: Boolean, tap: () -> Unit) {
    if (!first) Hair()
    val amount = (if (item.kind == MoneyKind.Fee) -item.amount else item.amount).signedDollars
    val what = (if (item.kind == MoneyKind.Fee) "Fee" else "Payout") + ", ${item.day.short}"
    Tap(tap, Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            Arrangement.spacedBy(12.dp),
            Alignment.CenterVertically,
        ) {
            if (stacked)
                Column {
                    Label(amount, 20, weight = Bold)
                    if (item.account.isNotEmpty()) Label(item.account, 18)
                    Ink(LocalSurface.current.soft) { Label(what, 16) }
                }
            else {
                Box(Modifier.width(76.dp)) { OneLine(amount, 20.sp, tracking = -0.02f) }
                Box(Modifier.weight(1f)) { Short(item.account.ifEmpty { "Something else" }, 18, weight = Regular) }
                Ink(LocalSurface.current.soft) { Short(what, 16) }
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
    val fee = kind == MoneyKind.Fee
    val words = listOf(app(if (fee) "I paid" else "I got paid"))
    val cancel = { pit.page = Page.FeesAndPayouts }
    fun save(account: String) {
        pit.ledger.add(Money(kind = kind, amount = amount, account = account, day = pit.day))
        cancel()
    }
    if (choosing)
        Asking(
            "",
            words + listOf(mine(amount.dollars), app(if (fee) "for" else "from"), blank),
            72,
            cancel,
            { choosing = false },
        ) {
            Tray(if (fee) "What was it for?" else "Which account? Its balance goes down by ${amount.dollars}.") {
                Many(340) {
                    for (account in pit.ledger.book.accounts) Answer(account.name, 31, 56) { save(account.name) }
                    Answer("something else", 31, 56) { save("") }
                }
            }
        }
    else
        Asking(if (fee) "Fee" else "Payout", words + if (amount > 0) mine(amount.dollars) else blank, 108, cancel) {
            Tray {
                Keypad(digits) { digits = it }
                Main(if (amount > 0) amount.dollars else "How much?", Modifier.padding(vertical = 8.dp), amount > 0) {
                    if (pit.ledger.book.accounts.isEmpty()) save("") else choosing = true
                }
            }
        }
}

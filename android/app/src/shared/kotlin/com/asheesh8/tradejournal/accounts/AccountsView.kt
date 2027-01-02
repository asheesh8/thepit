package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.PropAccount
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import com.asheesh8.tradejournal.rules.tradesWithoutTheirAccount
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Go
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Medium
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.SizeTile
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.TitleBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.rememberRuler
import com.asheesh8.tradejournal.shared.stacked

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
    val headline = account.sayRoom(pit.day)
    val line = account.explainRoom(pit.day)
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

fun PropAccount.sayRoom(day: TradingDay) = if (failed) "Failed" else room(day)?.dollars ?: ""

fun PropAccount.explainRoom(day: TradingDay): String {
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
val PropAccount.countsOpenProfit
    get() = rule == LimitRule.HighestBalance && !isLocked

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

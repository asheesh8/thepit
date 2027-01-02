package com.asheesh8.tradejournal.accounts

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.navigation.Tab
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Keypad
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Tray

/** What the firm shows right now, or where it closed. */
@Composable
fun BalanceView(id: String) {
    val pit = LocalPit.current
    var digits by rememberSaveable { mutableStateOf("") }
    val account = pit.ledger.account(id)
    if (account == null) {
        LaunchedEffect(Unit) { pit.show(Tab.Accounts) }
        return
    }
    val typed = digits.toIntOrNull()
    fun save(closed: Boolean) {
        pit.ledger.typeBalance(id, typed ?: return, closed, pit.checkIn)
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

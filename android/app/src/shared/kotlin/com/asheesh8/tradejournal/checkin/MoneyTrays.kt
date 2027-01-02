package com.asheesh8.tradejournal.checkin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Account
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.Choices
import com.asheesh8.tradejournal.shared.Counter
import com.asheesh8.tradejournal.shared.Huge
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalScale
import com.asheesh8.tradejournal.shared.LocalWidth
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Tray
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

private enum class RoomPage {
    Confirm,
    Edit,
    Pick,
}

@Serializable
private data class RoomDraft(val mode: RoomPage, val name: String, val amount: String, val focusAmount: Boolean = false)

/** Room left: filled in from the last account used, and the trader confirms it. */
@Composable
fun RoomTray(accounts: List<Account>, done: (Account) -> Unit) {
    val first = accounts.firstOrNull()
    var at by
        rememberDraft(RoomDraft.serializer()) {
            RoomDraft(
                if (first == null) RoomPage.Edit else RoomPage.Confirm,
                first?.name ?: "",
                first?.room?.toString() ?: "",
            )
        }
    val startNew = { at = RoomDraft(RoomPage.Edit, "", "") }
    if (at.mode == RoomPage.Confirm && first != null)
        Tray("Is this the room you have left on ${first.name}?") {
            Huge(first.room.dollars, (124 * LocalScale.current).toInt(), Modifier.padding(bottom = 16.dp))
            Main("Yes, ${first.room.dollars} left") { done(first) }
            Choices(
                "Fix the balance" to { at = at.copy(mode = RoomPage.Edit, amount = "", focusAmount = true) },
                "Other account" to { if (accounts.size > 1) at = at.copy(mode = RoomPage.Pick) else startNew() },
            )
        }
    else if (at.mode == RoomPage.Pick)
        Tray("Which account?") {
            for (account in accounts.drop(1).take(4)) Answer("${account.name}, ${account.room.dollars}", 30, 58) {
                done(account)
            }
            Answer("A new account", 30, 58, onClick = startNew)
        }
    else {
        val name = at.name.trim()
        val room = at.amount.toIntOrNull() ?: 0
        val typed = if (name.isNotEmpty() && room > 0) Account(name, room) else null
        Tray(
            "How many dollars before the account fails?" +
                if (accounts.any { it.name == at.name }) "" else " You’ll set its rules later."
        ) {
            Line(
                "Account name",
                at.name,
                30,
                capitals = KeyboardCapitalization.Words,
                focus = !at.focusAmount,
                next = true,
            ) {
                at = at.copy(name = it)
            }
            Line("Dollars left", at.amount, number = true, focus = at.focusAmount, done = { typed?.let(done) }) {
                at = at.copy(amount = it)
            }
            Main(
                if (typed == null) "Continue" else "${typed.room.dollars} left",
                Modifier.padding(top = 14.dp, bottom = 8.dp),
                typed != null,
            ) {
                typed?.let(done)
            }
        }
    }
}

private const val MOST_TRADES = 20

@Serializable
private data class StopDraft(
    val loss: Int,
    val trades: Int,
    /** They tapped a number to type it. */
    val typing: Boolean = false,
    val lossText: String = "",
    val tradesText: String = "",
    val focusTrades: Boolean = false,
)

/** The day's stop. It can never be more than the room left. */
@Composable
fun StopTray(room: Int, start: Stop?, note: String, done: (Stop) -> Unit) {
    var at by rememberDraft(StopDraft.serializer()) { StopDraft(minOf(start?.loss ?: 0, room), start?.trades ?: 0) }
    val stop = Stop(at.loss, at.trades)
    val ready = at.loss > 0 && at.trades > 0
    /** The tapped number starts empty, and the other keeps its value. */
    fun type(trades: Boolean) {
        at =
            at.copy(
                typing = true,
                focusTrades = trades,
                lossText = if (!trades || at.loss == 0) "" else "${at.loss}",
                tradesText = if (trades || at.trades == 0) "" else "${at.trades}",
            )
    }
    Tray("Where do you stop today?$note") {
        if (at.typing) {
            Line("Most you can lose", at.lossText, number = true, focus = !at.focusTrades, next = true) {
                at = at.copy(lossText = it, loss = minOf(it.toIntOrNull() ?: 0, room))
            }
            Line(
                "Most trades",
                at.tradesText,
                number = true,
                focus = at.focusTrades,
                done = { if (ready) done(stop) },
            ) {
                at = at.copy(tradesText = it, trades = minOf(it.toIntOrNull() ?: 0, MOST_TRADES))
            }
        } else
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(24.dp)) {
                val width = LocalWidth.current / 2 - 14.dp
                Box(Modifier.weight(1f)) {
                    Counter(at.loss, at.loss.dollars, "most you can lose", 50, 0..room, width, { type(false) }) {
                        at = at.copy(loss = it)
                    }
                }
                Box(Modifier.weight(1f)) {
                    Counter(at.trades, "${at.trades}", "most trades", 1, 0..MOST_TRADES, width, { type(true) }) {
                        at = at.copy(trades = it)
                    }
                }
            }
        Main(if (ready) "Stop at ${stop.label}" else "Continue", Modifier.padding(top = 14.dp, bottom = 8.dp), ready) {
            done(stop)
        }
    }
}

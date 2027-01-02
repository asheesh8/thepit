package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

@Serializable
private data class Weekly(val answered: Boolean = false, val broke: Limits = Limits.kept, val change: String = "")

/** Once a week: the limit broken most, and one thing to change. */
@Composable
fun WeekView(week: TradingDay) {
    val pit = LocalPit.current
    var at by rememberDraft(Weekly.serializer()) { Weekly() }
    val cancel = { pit.page = Page.TheWeek(week) }
    if (!at.answered) {
        val closings = week.week.mapNotNull(pit.ledger::closing)
        val options =
            Limits.entries
                .filter { it != Limits.kept }
                .map { kept -> kept to closings.count { it.traded && it.outcome == kept } }
                .sortedByDescending { it.second }
        Asking("Week of ${week.short}", listOf(app("This week I mostly"), blank), 76, cancel) {
            Tray("What did you do most?") {
                if (closings.all { it.keptLimits })
                    Answer("kept my limits", 34, 58) { at = at.copy(answered = true, broke = Limits.kept) }
                for ((kept, days) in options) Answer(kept.label + if (days > 0) ", ${days.of("day")}" else "", 32, 56) {
                    at = at.copy(answered = true, broke = kept)
                }
            }
        }
        return
    }
    fun save() {
        val text = at.change.trim()
        if (text.isEmpty()) return
        pit.ledger.change { book ->
            book.copy(
                weeks =
                    book.weeks.filter { it.week != week } + WeekNote(week, at.broke.takeIf { it != Limits.kept }, text)
            )
        }
        cancel()
    }
    // Fees against payouts this month, if any were written down.
    val items = pit.ledger.book.money.filter { it.day.year == pit.day.year && it.day.month == pit.day.month }
    fun total(kind: MoneyKind) = items.filter { it.kind == kind }.sumOf { it.amount }
    val fees = total(MoneyKind.fee)
    val money =
        if (fees == 0) emptyList()
        else
            listOf(
                app("This month I paid"),
                mine(fees.dollars),
                app("in fees and was paid"),
                mine("${total(MoneyKind.payout).dollars}."),
            )
    Asking(
        "",
        listOf(app("This week I mostly"), mine("${at.broke.label}.")) +
            money +
            app("Next week I change one thing:") +
            (if (at.change.isEmpty()) blank else mine(at.change)),
        48,
        cancel,
        { at = at.copy(answered = false) },
    ) {
        Tray("One thing, small enough to do every day.") {
            Line("The one change", at.change, done = ::save) { at = at.copy(change = it) }
            Main("Keep it", Modifier.padding(vertical = 12.dp), at.change.isNotBlank(), ::save)
        }
    }
}

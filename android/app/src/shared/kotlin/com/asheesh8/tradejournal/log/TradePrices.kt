package com.asheesh8.tradejournal.log

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.playbook.LeaveMissingPage
import com.asheesh8.tradejournal.rules.TradeDetails
import com.asheesh8.tradejournal.rules.price
import com.asheesh8.tradejournal.rules.read
import com.asheesh8.tradejournal.rules.readPrice
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Regular
import com.asheesh8.tradejournal.shared.Short
import com.asheesh8.tradejournal.shared.fixed
import com.asheesh8.tradejournal.shared.rememberDraft
import com.asheesh8.tradejournal.shared.stacked
import com.asheesh8.tradejournal.shared.style
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

/** What is typed for one trade. All of it can stay empty. */
@Serializable
private data class PricesDraft(val entry: String, val exit: String, val risk: String) {
    fun read() = TradeDetails(readPrice(entry), readPrice(exit), risk.toIntOrNull()?.takeIf { it > 0 })
}

private fun startDraft(details: TradeDetails?): PricesDraft {
    fun typed(price: Double?) = price?.price?.replace(",", "").orEmpty()
    return PricesDraft(
        typed(details?.entry),
        typed(details?.exit),
        details?.risk?.toString().orEmpty(),
    )
}

@Composable
fun TradePricesView(id: String) {
    val pit = LocalPit.current
    val trade = pit.ledger.book.trades.firstOrNull { it.id == id } ?: return LeaveMissingPage()
    var draft by rememberDraft(PricesDraft.serializer()) { startDraft(trade.details) }
    BlocksPage(
        "Entry, exit and risk",
        panel = {
            Button("Keep it") {
                pit.ledger.writeDetails(id, draft.read())
                pit.back()
            }
            Gap(4)
        },
    ) {
        Block {
            NumberLine("Got in at", draft.entry, isPrice = true) { draft = draft.copy(entry = it) }
            Hair()
            NumberLine("Got out at", draft.exit, isPrice = true) { draft = draft.copy(exit = it) }
            Hair()
            NumberLine("Risked", draft.risk, isPrice = false) { draft = draft.copy(risk = it) }
        }
    }
}

/** A name at the left and a number to type at the right. Only a price may have a point in it. */
@Composable
private fun NumberLine(name: String, text: String, isPrice: Boolean, set: (String) -> Unit) {
    val surface = LocalSurface.current
    BasicTextField(
        text,
        { typed -> set(typed.filter { it in '0'..'9' || isPrice && it in ".," }.take(10)) },
        Modifier.fillMaxWidth().semantics { contentDescription = name },
        textStyle = style(24.dp.fixed, Bold).copy(textAlign = TextAlign.End),
        singleLine = true,
        cursorBrush = SolidColor(surface.mark),
        keyboardOptions = KeyboardOptions(keyboardType = if (isPrice) KeyboardType.Decimal else KeyboardType.Number),
        decorationBox = { typed ->
            Row(
                Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = 14.dp),
                Arrangement.spacedBy(12.dp),
                Alignment.CenterVertically,
            ) {
                Label(name, 18, weight = Regular)
                if (!isPrice && !stacked) Ink(surface.soft) { Label("dollars", 15) }
                Box(Modifier.weight(1f), Alignment.CenterEnd) {
                    if (text.isEmpty()) Ink(surface.soft) { Short("Add", 20, weight = Bold) }
                    typed()
                }
            }
        },
    )
}

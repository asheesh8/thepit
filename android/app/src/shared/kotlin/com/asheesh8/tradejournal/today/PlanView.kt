package com.asheesh8.tradejournal.today

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.answers
import com.asheesh8.tradejournal.rules.promised
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.Heading
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Symbol

/**
 * The plan as it was signed: what the day is held to. How they slept and felt is one tap further, because only they see
 * it.
 */
@Composable
fun SignedView(day: TradingDay) {
    val pit = LocalPit.current
    val checkIn = pit.checkIn(day) ?: return Missing()
    val signedAt = checkIn.signedAt ?: return Missing()
    val number = pit.store.signed.indexOfFirst { it.day == day } + 1
    Screen({
        Behind()
        Heading("My plan for ${day.name}")
    }) {
        Ground {
            Slip("Signed", LocalPlatform.current.time(signedAt), checkIn.promised, checkIn.answers.size, number)
            Block {
                Detail("How I slept and felt", first = true, symbol = Symbol.Moon) { pit.open(Page.Feelings(day)) }
                if (day == pit.day) Detail("News and sessions", symbol = Symbol.Clock) { pit.open(Page.News) }
            }
        }
    }
}

/** The answers that are only for the trader. */
@Composable
fun FeelingsView(day: TradingDay) {
    val checkIn = LocalPit.current.checkIn(day) ?: return Missing()
    val private = checkIn.answers.filter { it !in checkIn.promised }
    Screen({
        Behind()
        Heading("How I slept and felt")
    }) {
        Ground {
            Block { private.forEachIndexed { i, (name, answer) -> Detail(name, answer, first = i == 0, open = null) } }
            Ink(LocalSurface.current.soft) { Label("Only I can see this.", 16, Modifier.padding(horizontal = 2.dp)) }
        }
    }
}

/** The page's own subject is gone, so it goes back to where it was opened from. */
@Composable
private fun Missing() {
    val pit = LocalPit.current
    LaunchedEffect(Unit) { pit.back() }
}

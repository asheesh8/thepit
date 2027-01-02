package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.onClick
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.Waited
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.waitingFor
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.page
import com.asheesh8.tradejournal.shared.rememberDraft
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer

internal enum class Turn {
    Goal,
    Traded,
    Waited,
    Kept,
    Hit,
    Balance,
    Note,
    Sign,
}

@Serializable
internal data class Ending(
    val path: List<Turn>,
    val closing: Closing,
    val balance: Int? = null,
    val digits: String = "",
    val fixing: Boolean = false,
) {
    val turn
        get() = path.last()

    fun go(next: Turn) =
        copy(
            path = path + next,
            fixing = false,
            closing = if (next == Turn.Sign) closing.copy(note = closing.note.trim()) else closing,
        )

    fun back() = if (fixing) copy(fixing = false) else copy(path = path.dropLast(1))
}

/** What the trader can do while closing [day]. [draft] is where they are in it. */
internal class ClosingPages(private val pit: Pit, val day: TradingDay, draft: MutableState<Ending>) {
    var at by draft
    val closing
        get() = at.closing

    val trades = pit.ledger.trades(day)
    private val morning = pit.checkIn(day)
    val waitingFor = morning?.waitingFor

    /** What they signed that morning. Signing no trade means none. */
    val limits = if (morning?.notTrading == true) Stop(0, 0) else morning?.stop

    /** The account they traded that day, if the app can work out what its balance means. */
    val account =
        pit.ledger.book.accounts.firstOrNull {
            it.name == morning?.account?.name && it.rule != LimitRule.Unknown && !it.failed
        }

    /** The day as the questions call it. */
    val dayInWords = if (day == pit.day) "today" else day.name

    /** How many questions there are, by what has been said so far. The last one is signing. */
    val questions: Int
        get() {
            val aboutTheDay =
                when {
                    !closing.traded -> if (waitingFor == null) 0 else 1
                    account == null -> 2
                    else -> 3
                }
            val noteAndSigning = 2
            return (if (closing.goalNote != null) 1 else 0) +
                (if (trades.isEmpty()) 1 else 0) +
                aboutTheDay +
                noteAndSigning
        }

    fun answer(next: Turn, set: (Closing) -> Closing) {
        at = at.copy(closing = set(closing)).go(next)
    }

    fun goBack() {
        at = at.back()
    }

    fun cancel() {
        pit.page = Page.Tabs
    }

    fun sign() {
        val balance = at.balance
        if (closing.traded && balance != null && account != null)
            pit.ledger.update(account.id) { it.typeBalance(balance, closed = true) }
        pit.ledger.close(closing.copy(signedAt = Clock.now))
        pit.page = Page.Tabs
    }
}

private fun startEnding(pit: Pit, day: TradingDay): Ending {
    val goal = pit.ledger.noteForToday(day)?.second
    val count = pit.ledger.trades(day).size
    val first = if (goal != null) Turn.Goal else if (count > 0) Turn.Kept else Turn.Traded
    val earlierNote = pit.ledger.book.reopened?.takeIf { it.day == day }?.note ?: ""
    return Ending(
        listOf(first),
        Closing(day, traded = count > 0, goalNote = goal, note = earlierNote, count = count),
    )
}

/** Closing the day, signed the same way as the morning. */
@Composable
fun CloseView(day: TradingDay) {
    val pit = LocalPit.current
    val draft = rememberDraft(Ending.serializer()) { startEnding(pit, day) }
    val pages = ClosingPages(pit, day, draft)
    when (pages.at.turn) {
        Turn.Goal -> Ask(pages, 60) { GoalTray(pages) }
        Turn.Traded -> Ask(pages, 100) { TradedTray(pages) }
        Turn.Waited -> Ask(pages, 66) { WaitedTray(pages) }
        Turn.Kept -> Ask(pages, 84) { KeptTray(pages) }
        Turn.Hit -> Ask(pages, 66) { HitTray(pages) }
        Turn.Balance -> {
            val account = pages.account
            if (account == null) LaunchedEffect(Unit) { pages.at = pages.at.go(Turn.Note) }
            else Ask(pages, 56) { BalanceTray(pages, account) }
        }
        Turn.Note -> Ask(pages, 50) { NoteTray(pages) }
        Turn.Sign -> SignTheClose(pages)
    }
}

/** One question, under what has been said so far. */
@Composable
private fun Ask(pages: ClosingPages, largest: Int, tray: @Composable () -> Unit) {
    val at = pages.at
    val back = if (at.path.size > 1 || at.fixing) pages::goBack else null
    Asking(pages.day.name, pages.sentence, largest, pages::cancel, back, at.path.size to pages.questions, tray)
}

@Composable
private fun SignTheClose(pages: ClosingPages) {
    LocalPlatform.current.Back(true, pages::goBack)
    HoldPage(
        pages.sentence,
        50f,
        "Hold to close the day",
        "Hold to close the day",
        "Can’t hold? Tap here instead",
        done = pages::sign,
    ) {
        TopBar("Back", pages::goBack) { Small("Cancel", onClick = pages::cancel) }
    }
}

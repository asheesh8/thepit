package com.asheesh8.tradejournal.review

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.Waited
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.balance
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.ended
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.times
import com.asheesh8.tradejournal.rules.unended
import com.asheesh8.tradejournal.rules.waitingFor

/** The day in one sentence, as far as it was answered. The open question is a blank at the end. */
internal val ClosingPages.sentence: List<Phrase>
    get() {
        val turn = at.turn
        // The keyboard takes half the page, so the note is asked for on its own.
        if (turn == Turn.Note)
            return listOf(app("Next time,"), if (closing.note.isEmpty()) blank else mine(closing.note))
        if (turn == Turn.Goal) return sayGoal(isOpen = true)
        val goal = sayGoal(isOpen = false)
        // Nothing comes after a blank.
        if (blank in goal) return goal
        if (turn == Turn.Traded) return goal + app("I") + blank
        val day = goal + if (closing.traded) sayTraded(turn) else sayWaited(turn)
        if (blank in day || turn == Turn.Balance || closing.note.isEmpty()) return day
        return day + app("Next time,") + mine(closing.note.ended)
    }

/** How last session's note went, if there was one. */
private fun ClosingPages.sayGoal(isOpen: Boolean): List<Phrase> {
    val note = closing.goalNote ?: return emptyList()
    val goal = closing.goal
    if (isOpen || goal == null) return listOf(app("I told myself:"), mine(note.ended), app("I"), blank)
    return listOf(app("I told myself"), mine("${note.unended},"), app("and"), mine("${goal.label}."))
}

private fun ClosingPages.sayTraded(turn: Turn): List<Phrase> {
    val count = trades.size
    val traded = if (count > 0) listOf(app("I traded"), mine(count.times), app("and")) else listOf(app("I traded and"))
    if (turn == Turn.Kept || closing.kept == null) return traded + blank
    val result = traded + closing.result + app("It hit me")
    val hit = closing.hit
    if (turn == Turn.Hit || hit == null) return result + blank
    val felt = result + mine("${hit.label}.")
    // The balance is confirmed on its own page, so the last reading leaves it out.
    if (turn != Turn.Balance || account == null) return felt
    val typed = at.digits.toIntOrNull()?.takeIf { at.fixing }
    return felt + app("${account.name} closed at") + if (typed == null) blank else mine(typed.balance)
}

private fun ClosingPages.sayWaited(turn: Turn): List<Phrase> {
    val words = listOf(app("I"), mine("didn’t trade,"), app("and that counts."))
    val setup = app((waitingFor ?: return words).replaceFirstChar { it.uppercase() })
    if (turn == Turn.Waited) return words + setup + blank
    return words + (closing.waited?.let { listOf(setup, mine("${it.label}.")) } ?: emptyList())
}

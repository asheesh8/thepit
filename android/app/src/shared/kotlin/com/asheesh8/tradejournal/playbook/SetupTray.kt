package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.checkin.startingWith
import com.asheesh8.tradejournal.rules.CheckIn
import com.asheesh8.tradejournal.rules.Own
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.shared.Answer
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Many
import com.asheesh8.tradejournal.shared.Plain
import com.asheesh8.tradejournal.shared.Tray

/** One thing that can be waited for: the trader's own strategy, or a setup the app knows. */
private data class SetupOption(val setup: Setup, val own: Own? = null) {
    val label
        get() = own?.name ?: setup.label
}

/** With two or more strategies, this many answers stand on the page before "another setup". */
private const val FIRST_ANSWERS = 3

/**
 * "What setup are you waiting for?" With strategies of their own, a trader sees those first and the rest one tap away.
 * Sitting out is always on the page.
 */
@Composable
fun SetupTray(
    strategies: List<Own>,
    previous: CheckIn?,
    /** "Yesterday's is first.", when something from last time is. */
    note: (Boolean) -> String,
    chooseOwn: (Own) -> Unit,
    chooseSetup: (Setup) -> Unit,
) {
    var showsMore by rememberSaveable { mutableStateOf(false) }
    val mine = strategies.map { SetupOption(Setup.Own, it) }
    val known = mine + Setup.builtIn.map { SetupOption(it) }
    val sitOut = SetupOption(Setup.None)
    val last = previous?.let { day ->
        (known + sitOut).firstOrNull { it.setup == day.setup && it.own?.id == day.own?.id }
    }
    val first =
        when (strategies.size) {
            0 -> (known + sitOut).startingWith(last)
            1 -> known.startingWith(last.takeIf { it != sitOut }) + sitOut
            else -> known.startingWith(last.takeIf { it != sitOut }).take(FIRST_ANSWERS)
        }

    @Composable
    fun Option(option: SetupOption) =
        Answer(option.label, 28, 46) { option.own?.let(chooseOwn) ?: chooseSetup(option.setup) }

    val question = "What setup are you waiting for?"
    if (showsMore) {
        LocalPlatform.current.Back(true) { showsMore = false }
        Tray(question) {
            Many(340) { for (option in known - first.toSet()) Option(option) }
            Plain("Back to mine") { showsMore = false }
        }
        return
    }
    Tray(question + note(last != null)) {
        for (option in first) Option(option)
        if (strategies.size > 1) {
            Answer("another setup", 28, 46) { showsMore = true }
            Option(sitOut)
        }
    }
}

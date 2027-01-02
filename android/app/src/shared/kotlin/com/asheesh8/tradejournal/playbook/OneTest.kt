package com.asheesh8.tradejournal.playbook

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.floor.Typing
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.shared.Behind
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Sure
import com.asheesh8.tradejournal.shared.Told
import kotlin.math.roundToInt

/** One test, with room for what it taught. */
@Composable
fun OneTestView(id: String) {
    val pit = LocalPit.current
    val test = pit.playbook.book.tests.firstOrNull { it.id == id } ?: return LeaveMissingPage()
    /** The note while it is being written. */
    var draft by rememberSaveable { mutableStateOf<String?>(null) }
    var isRemoving by rememberSaveable { mutableStateOf(false) }
    Screen(
        top = {
            Behind(more = { isRemoving = !isRemoving })
            LocalPlatform.current.Back(draft != null || isRemoving) {
                draft = null
                isRemoving = false
            }
            StrategyTitle("One test", "On an old chart. It isn’t in my journal.")
        },
        panel = {
            val note = draft
            if (isRemoving)
                Sure("Remove this test?", no = { isRemoving = false }) {
                    pit.back()
                    pit.playbook.removeTest(id)
                }
            else if (note != null) {
                Typing("What did it teach me?", note) { draft = it }
                Button("Keep the note", Modifier.padding(top = 12.dp, bottom = 4.dp)) {
                    pit.playbook.writeTestNote(id, note)
                    draft = null
                }
            }
        },
    ) {
        Ground {
            Block {
                val side = test.side.label.replaceFirstChar(Char::uppercase)
                Detail("Result", test.short, first = true, open = null)
                Detail("Trade", "$side ${test.market}", open = null)
                Detail(
                    "In dollars",
                    test.result?.roundToInt()?.signedDollars ?: "not known",
                    open = null,
                )
                if (test.note.isEmpty()) Detail("Note", "Add") { draft = "" }
                else Told("Note", test.note) { draft = test.note }
            }
        }
    }
}

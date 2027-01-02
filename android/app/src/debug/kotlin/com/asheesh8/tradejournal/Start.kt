package com.asheesh8.tradejournal

import android.content.Intent
import com.asheesh8.tradejournal.rules.Calls
import com.asheesh8.tradejournal.rules.FloorHome
import com.asheesh8.tradejournal.rules.Ledger
import java.io.File
import kotlinx.coroutines.CoroutineScope

/** Test builds can open made-up days, kept apart from the trader's own. */
fun PitApp.start(intent: Intent): Pit {
    val arguments = intent.getStringArrayExtra("arguments") ?: return kept()
    return Samples.pit(File(cacheDir, "samples"), arguments.toList())
}

/** Until there is a server, a test build shows the Floor with made-up people. */
fun PitApp.pretend(ledger: Ledger): FloorHome? = PretendFloor(ledger, File(filesDir, "pretend-signed"))

/** Made-up people can be called too. Their phones are in this one, and there is no sound. */
fun pretendCalls(home: FloorHome?, scope: CoroutineScope): Calls? =
    (home as? PretendFloor)?.let { PretendCalls(it, scope).mine }

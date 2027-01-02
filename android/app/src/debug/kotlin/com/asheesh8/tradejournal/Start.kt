package com.asheesh8.tradejournal

import android.content.Intent
import com.asheesh8.tradejournal.calls.PretendCalls
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.floor.PretendFloor
import java.io.File
import kotlinx.coroutines.CoroutineScope

/** Test builds can open made-up days, kept apart from the trader's own. */
fun PitApp.start(intent: Intent): Pit {
    val arguments = intent.getStringArrayExtra("arguments") ?: return kept()
    return Samples.pit(File(cacheDir, "samples"), arguments.toList())
}

/** Until there is a server, a test build shows the Floor with made-up people. */
fun PitApp.pretend(ledger: Ledger): FloorService? = PretendFloor(ledger, File(filesDir, "pretend-signed"))

/** Made-up people can be called too. Their phones are in this one, and there is no sound. */
fun pretendCalls(service: FloorService?, scope: CoroutineScope): Calls? =
    (service as? PretendFloor)?.let { PretendCalls(it, scope).mine }

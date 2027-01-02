package com.asheesh8.tradejournal

import android.content.Intent
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.journal.Ledger
import kotlinx.coroutines.CoroutineScope

/** The app people install only ever opens what is kept on the phone. */
fun PitApp.start(@Suppress("UNUSED_PARAMETER") intent: Intent): Pit = kept()

/** No made-up people either: without a server there is no Floor. */
fun PitApp.pretend(@Suppress("UNUSED_PARAMETER") ledger: Ledger): FloorService? = null

@Suppress("UNUSED_PARAMETER") fun pretendCalls(service: FloorService?, scope: CoroutineScope): Calls? = null

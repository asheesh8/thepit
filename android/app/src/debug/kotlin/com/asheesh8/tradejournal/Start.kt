package com.asheesh8.tradejournal

import android.content.Intent
import java.io.File

/** Test builds can open made-up days, kept apart from the trader's own. */
fun PitApp.start(intent: Intent): Pit {
    val arguments = intent.getStringArrayExtra("arguments") ?: return kept()
    return Samples.pit(File(cacheDir, "samples"), arguments.toList())
}

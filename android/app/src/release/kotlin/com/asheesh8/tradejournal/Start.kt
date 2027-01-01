package com.asheesh8.tradejournal

import android.content.Intent

/** The app people install only ever opens what is kept on the phone. */
fun PitApp.start(@Suppress("UNUSED_PARAMETER") intent: Intent): Pit = kept()

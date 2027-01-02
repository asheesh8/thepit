package com.asheesh8.tradejournal.shared

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** Waits in real time, off the screen's own clock, which tests can stop and start. */
suspend fun pause(seconds: Long) = withContext(Dispatchers.Default) { delay(seconds * 1000) }

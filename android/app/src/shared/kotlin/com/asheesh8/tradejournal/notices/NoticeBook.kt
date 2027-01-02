package com.asheesh8.tradejournal.notices

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.data.notices.Notice
import com.asheesh8.tradejournal.data.notices.NoticesService
import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.io.IOException
import java.time.Instant
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

/** What others did about me, and how much of it I haven't seen. The bell at the top of each tab looks here. */
class NoticeBook(
    /** Null when the app has no server. */
    private val service: NoticesService?,
    /** Remembers when each account on this phone last looked. */
    private val file: File,
) {
    /** Newest first. Null until they arrive. */
    var notices by mutableStateOf<List<Notice>?>(null)
        private set

    /** Everything after this moment is new. */
    var seenUntil by mutableStateOf(Instant.EPOCH)
        private set

    private var trader: String? = null

    val hasNew
        get() = findNew(seenUntil).isNotEmpty()

    fun findNew(since: Instant): List<Notice> = notices.orEmpty().filter { it.at > since }

    /** Can throw, like everything that talks to the server. */
    suspend fun load(trader: String) {
        val service = service ?: return
        if (this.trader != trader) {
            forget()
            this.trader = trader
            seenUntil = Instant.ofEpochMilli(readSeenTimes()[trader] ?: 0)
        }
        val found = service.loadNotices()
        // Someone else may have signed in on the way.
        if (this.trader == trader) notices = found
    }

    /** The trader is looking at them now. */
    fun markSeen() {
        val trader = trader ?: return
        val newest = notices?.firstOrNull()?.at ?: return
        if (newest <= seenUntil) return
        seenUntil = newest
        // Rounded up, or the newest one would be new again after the app was closed.
        val times = readSeenTimes() + (trader to newest.toEpochMilli() + 1)
        try {
            file.parentFile?.mkdirs()
            file.writeText(json.encodeToString(seenTimes, times))
        } catch (_: IOException) {
            // Only the mark on the bell, so nothing is lost if the phone is full.
        }
    }

    /** For when somebody else signs in. */
    fun forget() {
        trader = null
        notices = null
        seenUntil = Instant.EPOCH
    }

    fun erase() {
        forget()
        file.delete()
    }

    private fun readSeenTimes(): Map<String, Long> =
        try {
            if (file.exists()) json.decodeFromString(seenTimes, file.readText()) else emptyMap()
        } catch (_: IllegalArgumentException) {
            emptyMap()
        } catch (_: IOException) {
            emptyMap()
        }

    private companion object {
        val seenTimes = MapSerializer(String.serializer(), Long.serializer())
    }
}

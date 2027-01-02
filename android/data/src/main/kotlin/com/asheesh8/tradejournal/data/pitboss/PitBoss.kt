package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.journal.SavedFile
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Time
import java.io.File
import java.time.Instant
import kotlinx.serialization.Serializable

/**
 * A blunt read of one trade or one closed day, by an AI. It gets only the words the trader has seen and sent. What it
 * answers is kept on this phone and is never synced.
 */
class PitBoss(file: File?, private val sync: Sync, private val ledger: Ledger) {
    /** Why no answer came back. */
    enum class Trouble {
        SignedOut,
        Offline,
        /** The server allows a number of answers a day, for each trader and for everyone together. */
        DoneForToday,
        CannotAnswer,
    }

    @Serializable
    internal data class Saved(
        /** When the trader agreed to send words to the AI. Null until then, and nothing is sent. */
        @Serializable(Time::class) val agreedAt: Instant? = null,
        /** By the subject's key. */
        val critiques: Map<String, Critique> = emptyMap(),
    )

    // A file that can't be read costs the trader old answers, never their journal. It starts over
    // and asks for the yes
    // again.
    private val kept = SavedFile(file, Saved.serializer()) { Saved() }

    /** Called after every change, so the screens can follow. */
    var changed: () -> Unit = {}

    /** An answer didn't reach the phone's storage. It is shown, and lost when the app closes. */
    val saveFailed
        get() = kept.failed

    var subjectBeingRead: BossSubject? = null
        private set

    /** Goes up when everything is deleted, so an answer that was on its way is thrown out. */
    private var timesErased = 0

    init {
        forgetDeletedSubjects()
    }

    val hasAgreed
        get() = kept.value.agreedAt != null

    val critiques
        get() = kept.value.critiques

    fun findCritique(subject: BossSubject) = critiques[subject.key]

    fun agree() {
        if (!hasAgreed) keep { it.copy(agreedAt = Clock.now) }
    }

    /**
     * Sends the words and keeps the answer. Gives back what went wrong, or null. Nothing leaves the phone before the
     * trader has agreed.
     */
    suspend fun ask(subject: BossSubject, words: String): Trouble? {
        val canBeRead = words.isNotEmpty() && words.length <= CHARACTER_LIMIT
        if (!hasAgreed || !canBeRead || subjectBeingRead != null || sync.server == null) return Trouble.CannotAnswer
        if (!sync.isOn) return Trouble.SignedOut

        val timesErasedBefore = timesErased
        setSubjectBeingRead(subject)
        try {
            val answer = sync.ask { server, session ->
                server.askPitBoss(subject.kind, words, session)
            }
            val isStillWanted = timesErased == timesErasedBefore && stillExists(subject.key)
            if (isStillWanted) keepAnswer(subject, words, answer)
            return null
        } catch (failure: Server.Failure) {
            return explain(failure)
        } finally {
            // After an erase, this may already belong to a newer question.
            if (timesErased == timesErasedBefore) setSubjectBeingRead(null)
        }
    }

    private fun explain(failure: Server.Failure) =
        when {
            failure is Server.Failure.Refused -> Trouble.SignedOut
            failure is Server.Failure.Unreachable -> Trouble.Offline
            failure is Server.Failure.TurnedDown && failure.status == 429 -> Trouble.DoneForToday
            else -> Trouble.CannotAnswer
        }

    private fun keepAnswer(subject: BossSubject, words: String, answer: BossAnswer) {
        val critique = Critique(words, answer.text, Clock.now, answer.parts)
        keep { it.copy(critiques = it.critiques + (subject.key to critique)) }
    }

    fun forget(subject: BossSubject) = keep { it.copy(critiques = it.critiques - subject.key) }

    /** Deletes the answers about trades and days the trader has deleted. */
    fun forgetDeletedSubjects() {
        // A journal that couldn't be read says nothing about what was deleted.
        if (ledger.hasNoReadableBook) return
        val remaining = critiques.filterKeys(::stillExists)
        if (remaining.size != critiques.size) keep { it.copy(critiques = remaining) }
    }

    /** Takes back the yes, and deletes every answer. */
    fun erase() {
        timesErased++
        subjectBeingRead = null
        kept.erase()
        changed()
    }

    private fun stillExists(key: String): Boolean {
        val book = ledger.book
        val hasTrade =
            book.trades.any {
                BossSubject.OneTrade(it.id).key == key || BossSubject.OneDay(it.day).key == key
            }
        return hasTrade || book.closings.any { BossSubject.OneDay(it.day).key == key }
    }

    private fun setSubjectBeingRead(subject: BossSubject?) {
        subjectBeingRead = subject
        changed()
    }

    private fun keep(edit: (Saved) -> Saved) {
        kept.set(edit(kept.value))
        changed()
    }

    companion object {
        /** The most the server reads at once, counted the way the server counts. */
        const val CHARACTER_LIMIT = 3000
    }
}

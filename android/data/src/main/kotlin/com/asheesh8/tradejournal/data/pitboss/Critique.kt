package com.asheesh8.tradejournal.data.pitboss

import com.asheesh8.tradejournal.rules.Time
import com.asheesh8.tradejournal.rules.TradingDay
import java.time.Instant
import kotlinx.serialization.Serializable

/** What Pit Boss can be asked about: one trade, or one closed day. */
@Serializable
sealed interface BossSubject {
    /** The name its answer is saved under. */
    val key: String
    /** The word the server knows it by. */
    val kind: String

    @Serializable
    data class OneTrade(val id: String) : BossSubject {
        override val key
            get() = "trade ${id.lowercase()}"

        override val kind
            get() = "trade"
    }

    @Serializable
    data class OneDay(val day: TradingDay) : BossSubject {
        override val key
            get() = "day ${day.key}"

        override val kind
            get() = "day"
    }
}

/** What the server sends back. The names are the server's. */
@Serializable data class BossAnswer(val text: String, val parts: CritiqueParts? = null)

/** An answer, kept with the words it was about. */
@Serializable
data class Critique(
    /** What was sent, so the answer can always be read beside it. */
    val words: String,
    val text: String,
    @Serializable(Time::class) val answeredAt: Instant,
    /**
     * Null when the reply is no critique, such as when the trader needs kind words instead. Then [text] is all there
     * is.
     */
    val parts: CritiqueParts? = null,
) {
    /**
     * The first sentence and everything after it, for a page that says the first one larger. The first is null when it
     * is too long to read as a headline.
     */
    val openingAndRest: Pair<String?, String>
        get() {
            val all = text.paragraphsWithoutMarks.joinToString("\n\n")
            val firstSentence = FIRST_SENTENCE.matchAt(all, 0)?.value.orEmpty()
            if (firstSentence.isEmpty() || firstSentence.length > 80) return null to all
            return firstSentence to all.drop(firstSentence.length).trim()
        }

    private companion object {
        val FIRST_SENTENCE = Regex("""[^\n]+?(?:[.!?]+(?=\s|$)|(?=\n|$))""")
    }
}

/** A critique in the parts the server names. The app never works them out from the text. */
@Serializable
data class CritiqueParts(
    val verdict: String,
    val happened: String,
    /** Null when there was nothing to praise. */
    val right: String? = null,
    val next: String,
) {
    /** The one thing to do differently, as plain text. */
    val nextTime
        get() = next.onOneLine

    /** Why it says so, by label. Each opens on its own page. One with nothing in it is left out. */
    val reasons: List<Pair<String, String>>
        get() {
            val all =
                listOf(
                    "What happened" to happened.onOneLine,
                    "What you did right" to right.orEmpty().onOneLine,
                )
            return all.filter { (_, text) -> text.isNotEmpty() }
        }
}

/** An AI sometimes writes Markdown around its words. The app shows plain text, so the marks go. */
private val String.paragraphsWithoutMarks: List<String>
    get() = replace(Regex("[*`]+"), "").lines().map { it.trim('#', ' ', '\t', '\r') }.filter { it.isNotEmpty() }

private val String.onOneLine
    get() = paragraphsWithoutMarks.joinToString(" ")

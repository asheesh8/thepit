package com.asheesh8.tradejournal.rules

import java.time.Instant
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Where a request stands. The names are the database's. */
@Serializable
enum class RequestStatus(val label: String) {
    @SerialName("open") Waiting("Waiting"),
    @SerialName("planned") Planned("Planned"),
    @SerialName("building") Building("Being built"),
    @SerialName("shipped") Built("Built"),
    @SerialName("declined") NotNow("Not now");

    /** Once something is built or turned down, there is nothing left to vote for. */
    val acceptsVotes
        get() = this != Built && this != NotNow
}

/** Something a trader asked the app to do. */
@Serializable
data class FeatureRequest(
    val id: String,
    @SerialName("by") val authorId: String,
    @SerialName("name") val authorName: String = "",
    val title: String,
    /** Why it would help. Empty when they gave no reason. */
    @SerialName("details") val reason: String = "",
    val status: RequestStatus = RequestStatus.Waiting,
    @SerialName("at") @Serializable(Millis::class) val askedAt: Instant,
    @SerialName("votes") val voteCount: Int = 0,
    @SerialName("mine") val hasMyVote: Boolean = false,
) {
    /** The website let people have no name. */
    val shownAuthor
        get() = authorName.ifEmpty { "Someone" }

    val voteLabel
        get() = if (voteCount == 0) "Me too" else "Me too $voteCount"

    companion object {
        /** The server's limit too. */
        const val LONGEST_TITLE = 100
        /** Shorter than the server's 1,000, so that a request stays quick to read. */
        const val LONGEST_REASON = 300
    }
}

/** Everything asked for, as the server sends it. */
@Serializable
data class FeatureRequestList(
    /** This trader runs the app, so they can change where a request stands. */
    @SerialName("owner") val isOwner: Boolean = false,
    @SerialName("needs") val requests: List<FeatureRequest> = emptyList(),
)

// Already asked for

/** Words that nearly every request has, so they say nothing about whether two are alike. */
private val commonWords =
    setOf(
        "trade",
        "trades",
        "trading",
        "trader",
        "traders",
        "journal",
        "need",
        "want",
        "make",
        "show",
        "have",
    ) +
        setOf(
            "able",
            "would",
            "could",
            "that",
            "this",
            "them",
            "they",
            "your",
            "with",
            "when",
            "from",
            "into",
            "more",
        )

/**
 * The request that shares the most telling words with what is being typed, so the same thing isn't
 * asked twice.
 */
fun List<FeatureRequest>.findMostLike(typed: String): FeatureRequest? {
    val typedWords = typed.tellingWords
    fun countShared(request: FeatureRequest) = request.title.tellingWords.intersect(typedWords).size
    return filter { countShared(it) > 0 }.maxByOrNull(::countShared)
}

private val String.tellingWords: Set<String>
    get() = lowercase().split(Regex("[^\\p{L}]+")).filter { it.length > 3 }.toSet() - commonWords

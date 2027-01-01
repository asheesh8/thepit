package com.asheesh8.tradejournal.rules

/** A conversation that can be called, and who it's with. */
data class CallRoom(
    val id: String,
    /** A username, or a group's name. */
    val name: String,
    val isGroup: Boolean = false,
    /** Everyone else in the chat. In a direct message that is one person. */
    val people: List<FloorChat.Who> = emptyList(),
) {
    /** The other person in a direct message. */
    val other: FloorChat.Who?
        get() = people.singleOrNull().takeIf { !isGroup }

    constructor(chat: FloorChat) : this(chat.id, chat.name, chat.group, chat.people)

    fun findPerson(id: String) = people.find { it.id.equals(id, ignoreCase = true) }
}

/** One way to get a call through, as WebRTC wants it. */
data class CallRoute(
    val addresses: List<String>,
    val username: String? = null,
    val password: String? = null,
) {
    companion object {
        /**
         * Enough for most wifi and phone networks, and free. A strict network needs the relay that
         * the server adds.
         */
        val free =
            listOf(
                CallRoute(listOf("stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"))
            )
    }
}

/** How calls show up among a chat's messages, the same on the website. */
object CallWords {
    private const val STARTED = "📞"
    private val notesHeading = "📋 CALL NOTES\n" + "─".repeat(26) + "\n"

    fun startedBy(name: String) = "$STARTED @$name started a call. Tap to join."

    fun isCall(message: String) = message.startsWith(STARTED)

    fun fromNotes(notes: String) = notesHeading + notes

    /** The notes themselves, when a message is notes from a call. */
    fun findNotes(message: String): String? =
        message.removePrefix(notesHeading).takeIf { message.startsWith(notesHeading) }

    /** One line for the list of chats. */
    fun shorten(message: String): String {
        if (isCall(message)) return "started a call"
        return findNotes(message)?.let { "Call notes: $it" } ?: message
    }
}

package com.asheesh8.tradejournal.data.notices

/** A message that reached the phone while the app was closed. */
data class PushedMessage(
    /** The chat it was written in. */
    val room: String,
    val title: String,
    val words: String,
) {
    companion object {
        /** Null for anything else the server sends, such as a ring. */
        fun of(data: Map<String, String>): PushedMessage? {
            if (data["how"] != "tell") return null
            val name = data["name"] ?: return null
            val group = data["title"].orEmpty()
            return PushedMessage(
                room = data["room"] ?: return null,
                title = if (group.isEmpty()) name else "$name in $group",
                words = data["body"].orEmpty(),
            )
        }
    }
}

/** The server says that someone is calling. Who it is, the chat itself tells: see [Calls]. */
object PushedRing {
    /** The chat that is being called, or null when this is something else. */
    fun findRoom(data: Map<String, String>): String? = data["room"].takeIf { data["how"] == "ring" }
}

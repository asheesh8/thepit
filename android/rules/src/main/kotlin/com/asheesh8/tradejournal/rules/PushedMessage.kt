package com.asheesh8.tradejournal.rules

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

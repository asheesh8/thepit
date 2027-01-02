package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.data.floor.LiveFloorService

/** Where notices come from: ThePit's server, or made-up ones for trying the app out. */
interface NoticesService {
    /** What others did that is about me, newest first. */
    suspend fun loadNotices(): List<Notice>

    /** Tells the server what may interrupt me, so that it doesn't send the rest. */
    suspend fun saveChoices(choices: InterruptionChoices)
}

class LiveNotices(private val floor: LiveFloorService) : NoticesService {
    override suspend fun loadNotices() =
        floor.list("my_notices", Notice.serializer()).map { it.copy(photo = floor.ours(it.photo)) }

    override suspend fun saveChoices(choices: InterruptionChoices) {
        floor.call(
            "set_alerts",
            "p_calls" to choices.calls,
            "p_messages" to choices.messages,
            "p_groups" to choices.groups,
        )
    }
}

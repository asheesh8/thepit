package com.asheesh8.tradejournal.notices

import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.notices.InterruptionChoices
import com.asheesh8.tradejournal.data.notices.Notice
import com.asheesh8.tradejournal.data.notices.NoticesService
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Clock

/** Made-up notices about the trades on the pretend Floor. */
class PretendNotices(
    private val isEmpty: Boolean,
    /** As if there were no connection, until the trader tries again on the page. */
    private var failsOnce: Boolean,
    /** What this trader shared, newest first. */
    private val findMine: () -> List<FloorItem>,
    private val findPhoto: (name: String) -> String?,
) : NoticesService {
    /** They keep their times however often they are loaded. */
    private val openedAt = Clock.now

    /** The bell looks first, by itself, and then the page when it opens. */
    private var loads = 0

    override suspend fun loadNotices(): List<Notice> {
        loads++
        if (failsOnce && loads <= 2) throw Server.Failure.Unreachable()
        val trades = findMine().filter { it.kind == FloorItem.Kind.Trade }
        if (isEmpty || trades.size < 2) return emptyList()
        val (newest, older) = trades
        return listOf(
            notice("kofi", Notice.Kind.Props, minutesAgo = 12, about = newest),
            notice(
                "dee_trades",
                Notice.Kind.Comment,
                minutesAgo = 31,
                about = newest,
                words = "Clean. You waited for it.",
            ),
            notice("marcus", Notice.Kind.Props, minutesAgo = 44, about = newest),
            notice("lena_es", Notice.Kind.Follow, minutesAgo = 190),
            notice("lena_es", Notice.Kind.Props, minutesAgo = 200, about = newest),
            notice(
                "dee_trades",
                Notice.Kind.Callout,
                minutesAgo = 1_500,
                about = older,
                words = "Was this in the plan?",
            ),
            notice("marcus", Notice.Kind.Follow, minutesAgo = 4_400),
        )
    }

    override suspend fun saveChoices(choices: InterruptionChoices) = Unit

    private fun notice(
        name: String,
        kind: Notice.Kind,
        minutesAgo: Long,
        about: FloorItem? = null,
        words: String? = null,
    ) =
        Notice(
            id = "$name$kind$minutesAgo",
            kind = kind,
            name = name,
            photo = findPhoto(name),
            market = about?.symbol,
            words = words,
            tradeId = about?.id,
            at = openedAt.minusSeconds(minutesAgo * 60),
        )
}

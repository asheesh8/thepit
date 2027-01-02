package com.asheesh8.tradejournal.rules

import java.time.ZonedDateTime

/** What the check-ins say once there are enough of them. It counts, and never says why. */
data class Pattern(
    val id: String,
    /** "On short sleep" */
    val `when`: String,
    val broke: Int,
    val days: Int,
    val otherwise: String,
    val otherBroke: Int,
    val otherDays: Int,
) {
    private val gap
        get() = broke.toDouble() / days - otherBroke.toDouble() / otherDays

    data class Mistake(val tag: Tag, val lost: Int, val all: Int, val otherLost: Int, val otherAll: Int)

    data class Late(val off: Int, val all: Int, val earlyOff: Int, val earlyAll: Int)

    companion object {
        const val checkInsNeeded = 10
        /** Fewer days than this on either side is a coincidence, not a pattern. */
        const val daysNeeded = 5

        /** Days with both a signed check-in and a closing. */
        fun days(checkIns: List<CheckIn>, closings: List<Closing>): List<Pair<CheckIn, Closing>> {
            val closed = closings.associateBy { it.day }
            return checkIns.mapNotNull { checkIn -> closed[checkIn.day]?.let { checkIn to it } }
        }

        fun find(checkIns: List<CheckIn>, closings: List<Closing>): List<Pattern> {
            val days = days(checkIns, closings)
            if (days.size < checkInsNeeded) return emptyList()
            fun compare(id: String, `when`: String, otherwise: String, matches: (CheckIn) -> Boolean): Pattern? {
                val (yes, no) = days.partition { matches(it.first) }
                if (yes.size < daysNeeded || no.size < daysNeeded) return null
                return Pattern(
                    id,
                    `when`,
                    yes.count { !it.second.keptLimits },
                    yes.size,
                    otherwise,
                    no.count { !it.second.keptLimits },
                    no.size,
                )
            }
            return listOfNotNull(
                    compare("sleep", "On under six hours of sleep,", "On six or more,") { it.sleep?.isShort == true },
                    compare("argument", "After an argument I hadn’t fixed,", "On other days,") {
                        it.argument == Argument.notRight
                    },
                    compare("loss", "When I wanted to make back a loss,", "On other days,") { it.push == Push.loss },
                    compare("money", "When I needed the money,", "On other days,") { it.push == Push.money },
                    compare("heat", "When I was angry or anxious,", "On other days,") {
                        it.mood == Mood.angry || it.mood == Mood.anxious
                    },
                    compare("body", "Drinking, smoking or sick,", "On other days,") {
                        it.body != null && it.body != Body.fine
                    },
                )
                .filter { it.gap >= 0.2 }
                .sortedByDescending { it.gap }
        }

        /** What is still missing before sleep can be compared, once there are enough days. */
        fun missing(checkIns: List<CheckIn>, closings: List<Closing>): String? {
            val days = days(checkIns, closings)
            val short = days.count { it.first.sleep?.isShort == true }
            val long = days.size - short
            if (short < daysNeeded) return "${(daysNeeded - short).of("more short night")} and I can compare sleep."
            if (long < daysNeeded) return "${(daysNeeded - long).of("more full night")} and I can compare sleep."
            return null
        }

        /** Trades with one reason against every other trade. Both sides need five different days. */
        fun mistakes(trades: List<Trade>): List<Mistake> =
            Tag.entries.mapNotNull { tag ->
                val (some, others) = trades.partition { it.tag == tag }
                if (some.distinctBy { it.day }.size < daysNeeded || others.distinctBy { it.day }.size < daysNeeded) null
                else Mistake(tag, some.count { it.lost }, some.size, others.count { it.lost }, others.size)
            }

        /** Trades off plan after 10:30 in New York, against the ones before it. */
        fun late(trades: List<Trade>): Late? {
            val (late, early) =
                trades.partition {
                    val at = ZonedDateTime.ofInstant(it.at, newYork)
                    at.hour * 60 + at.minute in 10 * 60 + 30 until 17 * 60
                }
            if (late.size < daysNeeded || early.size < daysNeeded) return null
            val a = late.count { !it.inPlan }
            val b = early.count { !it.inPlan }
            return if (a.toDouble() / late.size - b.toDouble() / early.size >= 0.2) Late(a, late.size, b, early.size)
            else null
        }

        /** Trading days in a row with both the check-in and the closing done. Today counts once it is closed. */
        fun streak(checkIns: List<CheckIn>, closings: List<Closing>, today: TradingDay): Int {
            val done = days(checkIns, closings).map { it.first.day }.toSet()
            return generateSequence(if (today in done) today else today.previous) { it.previous }
                .takeWhile { it in done }
                .count()
        }
    }
}

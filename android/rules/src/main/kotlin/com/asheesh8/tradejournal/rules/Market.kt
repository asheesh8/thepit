package com.asheesh8.tradejournal.rules

import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The three sessions traders mark highs and lows from, by the opening hours of each city's own stock exchange. Hours
 * are kept in local time, so the weeks when only one side has changed its clocks come out right.
 */
enum class Session(
    val title: String,
    private val zone: ZoneId,
    private val usual: Pair<LocalTime, LocalTime>,
    /** Weekdays it is shut in 2027, from the exchange's own calendar. Days after 2027 count as open. */
    private val shut: String,
) {
    Asia(
        "Asia",
        ZoneId.of("Asia/Tokyo"),
        LocalTime.of(9, 0) to LocalTime.of(15, 30),
        "1/1 1/11 2/11 2/23 3/22 4/29 5/3 5/4 5/5 7/19 8/11 9/20 9/23 10/11 11/3 11/23 12/31",
    ),
    London(
        "London",
        ZoneId.of("Europe/London"),
        LocalTime.of(8, 0) to LocalTime.of(16, 30),
        "1/1 3/26 3/29 5/3 5/31 8/30 12/27 12/28",
    ),
    NewYork(
        "New York",
        com.asheesh8.tradejournal.rules.newYork,
        LocalTime.of(9, 30) to LocalTime.of(16, 0),
        "1/1 1/18 2/15 3/26 5/31 6/18 7/5 9/6 11/25 12/24",
    );

    data class Hours(val opens: Instant, val closes: Instant)

    private fun early(day: String) =
        when {
            this == London && (day == "12/24" || day == "12/31") -> LocalTime.of(12, 30)
            this == NewYork && day == "11/26" -> LocalTime.of(13, 0)
            else -> null
        }

    /** The hours on one local date, or null on a weekend or holiday. */
    private fun hours(date: LocalDate): Hours? {
        val day = "${date.monthValue}/${date.dayOfMonth}"
        val known = date.year == 2027
        if (
            date.dayOfWeek == DayOfWeek.SATURDAY ||
                date.dayOfWeek == DayOfWeek.SUNDAY ||
                known && day in shut.split(' ')
        )
            return null
        fun at(time: LocalTime) = ZonedDateTime.of(date, time, zone).toInstant()
        return Hours(at(usual.first), at((if (known) early(day) else null) ?: usual.second))
    }

    /** The hours inside a futures day, or null when it stays shut. */
    fun hours(day: TradingDay): Hours? = hours(LocalDate.of(day.year, day.month, day.day))

    fun isOpen(now: Instant): Hours? =
        hours(now.atZone(zone).toLocalDate())?.takeIf { now >= it.opens && now < it.closes }
}

/** The session a trade was taken in. Where two are open at once it is the one that opened last. */
val Trade.session: Session?
    get() = Session.entries.lastOrNull { it.isOpen(at) != null }

/** When the futures day begins: 6:00 PM in New York, the evening before. It is over 24 hours later. */
val TradingDay.opens: Instant
    get() = LocalDate.of(year, month, day).minusDays(1).atTime(18, 0).atZone(newYork).toInstant()

/** A US number or Fed event that can move the market, at the minute it comes out. */
data class Release(val kind: Kind, val at: Instant) {
    /** In this order, of two at the same minute, the bigger comes first. [title] starts a sentence as it is. */
    enum class Kind(
        val title: String,
        val meaning: String,
        /** Worth a warning. The rest are on the news page for whoever looks. */
        val isBig: Boolean,
        internal val time: LocalTime,
        internal val dates: String,
    ) {
        Jobs(
            "The jobs report",
            "How many people found work last month.",
            true,
            half,
            "1/8 2/5 3/5 4/2 5/7 6/4 7/2 8/6 9/3 10/8 11/5 12/3",
        ),
        Cpi(
            "CPI",
            "How fast prices are rising for shoppers.",
            true,
            half,
            "1/13 2/11 3/10 4/13 5/12 6/10 7/14 8/11 9/14 10/14 11/10 12/10",
        ),
        // The October 26-27 meeting is about strategy, with no rate decision.
        Fed(
            "The Fed decision",
            "Where the Fed sets interest rates.",
            true,
            LocalTime.of(14, 0),
            "1/27 3/17 4/28 6/9 7/28 9/15 11/17",
        ),
        FedTalk(
            "The Fed’s news conference",
            "The Fed’s chair takes questions.",
            true,
            LocalTime.of(14, 30),
            "1/27 3/17 4/28 6/9 7/28 9/15 11/17",
        ),
        Pce(
            "PCE inflation",
            "The inflation number the Fed watches.",
            true,
            half,
            "1/28 2/25 3/31 4/29 5/27 6/25 7/29 8/25 9/30 10/28 11/24 12/22",
        ),
        Gdp(
            "GDP",
            "How fast the economy is growing.",
            false,
            half,
            "1/28 2/25 3/31 4/29 5/27 6/25 7/29 8/25 9/30 10/28 11/24 12/22",
        ),
        Ppi(
            "PPI",
            "How fast prices are rising for businesses.",
            false,
            half,
            "1/14 2/12 3/12 4/14 5/13 6/11 7/15 8/10 9/10 10/15 11/12 12/15",
        ),
        Retail(
            "Retail sales",
            "How much shoppers spent.",
            false,
            half,
            "1/15 2/17 3/16 4/16 5/14 6/16 7/16 8/16 9/16 10/15 11/16 12/15",
        ),
        Openings(
            "Job openings",
            "How many jobs are waiting to be filled.",
            false,
            LocalTime.of(10, 0),
            "1/5 2/2 3/9 3/30 5/4 6/2 6/29 8/3 8/31 10/5 11/2 12/1",
        ),
        Durable(
            "Durable goods",
            "Orders for things built to last.",
            false,
            half,
            "1/27 2/25 3/25 4/27 5/27 6/25 7/28 8/25 9/27 10/27 11/24 12/22",
        ),
    }

    /**
     * Dates published by the Bureau of Labor Statistics, the Bureau of Economic Analysis, the Census Bureau and the
     * Federal Reserve, whose sites say they are in the public domain. They are copied here, so nothing is downloaded.
     * The offices do move dates now and then. To refresh: bls.gov/schedule, bea.gov/news/schedule,
     * census.gov/economic-indicators, federalreserve.gov/monetarypolicy/fomccalendars.htm. Checked January 1, 2027.
     */
    companion object {
        /** In time order. */
        val all: List<Release> =
            Kind.entries
                .flatMap { kind ->
                    kind.dates.split(' ').map { text ->
                        text.split('/').map(String::toInt).let { (month, day) ->
                            Release(kind, LocalDate.of(2027, month, day).atTime(kind.time).atZone(newYork).toInstant())
                        }
                    }
                }
                .sortedBy { it.at }

        fun on(day: TradingDay) = all.filter { TradingDay.at(it.at) == day }

        /** After the last of these dates the app says it doesn't know, and never that a day is quiet. */
        fun knows(day: TradingDay) = day.year == 2027 && day <= TradingDay(LocalDate.of(2027, 12, 22))

        /** The next big one still to come on a later day. */
        fun nextBig(day: TradingDay, now: Instant) = all.firstOrNull {
            it.kind.isBig && it.at > now && TradingDay.at(it.at) != day
        }

        /** The big one that comes out within the hour. Once it's out, there is nothing left to wait for. */
        fun soon(day: TradingDay, now: Instant) =
            on(day).firstOrNull { it.kind.isBig && it.at > now && it.at <= now.plusSeconds(3600) }
    }
}

private val half = LocalTime.of(8, 30)

/** "1 minute", "1 hour 20 minutes" */
fun wait(from: Instant, to: Instant): String {
    val minutes = maxOf(1, ((Duration.between(from, to).seconds + 59) / 60).toInt())
    return listOfNotNull((minutes / 60).takeIf { it > 0 }?.of("hour"), (minutes % 60).takeIf { it > 0 }?.of("minute"))
        .joinToString(" ")
}

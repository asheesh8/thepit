package com.asheesh8.tradejournal.rules

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs
import kotlinx.serialization.Serializable

/** The time the app goes by. Tests can move it, so pictures don't depend on when they are taken. */
object Clock {
    var shiftMillis = 0L
    /** To the millisecond, which is what gets saved. */
    val now: Instant
        get() = Instant.ofEpochMilli(System.currentTimeMillis() + shiftMillis)
}

val newYork: ZoneId = ZoneId.of("America/New_York")

/**
 * Futures days run from 6:00 PM to 5:00 PM New York time, so an evening belongs to the next day, and Friday evening
 * through Sunday belongs to Monday.
 */
@Serializable
data class TradingDay(
    val year: Int,
    val month: Int,
    val day: Int,
    /** Sunday is 1. */
    val weekday: Int,
) : Comparable<TradingDay> {
    constructor(date: LocalDate) : this(date.year, date.monthValue, date.dayOfMonth, date.dayOfWeek.value % 7 + 1)

    private val date: LocalDate
        get() = LocalDate.of(year, month, day)

    val name: String
        get() = names[weekday - 1]

    val shortName: String
        get() = name.take(3)

    /** "Dec 28" */
    val short: String
        get() = "${months[month - 1]} $day"

    /** "2027-01-01" */
    val key: String
        get() = String.format(Locale.US, "%04d-%02d-%02d", year, month, day)

    /** Noon in New York on this day. */
    val middle: Instant
        get() = date.atTime(LocalTime.NOON).atZone(newYork).toInstant()

    fun isDayBefore(other: TradingDay) = ChronoUnit.DAYS.between(date, other.date) == 1L

    /** Monday to Friday of this day's week. */
    val week: List<TradingDay>
        get() = (0L..4L).map { TradingDay(date.plusDays(it - (weekday - 2))) }

    /** The trading day before this one. Fridays come before Mondays. */
    val previous: TradingDay
        get() = TradingDay(date.minusDays(if (weekday == 2) 3 else 1))

    /** The trading day after this one. Mondays come after Fridays. */
    val next: TradingDay
        get() = TradingDay(date.plusDays(if (weekday == 6) 3 else 1))

    /** A time of day in New York on this day. */
    fun at(time: LocalTime): Instant = date.atTime(time).atZone(newYork).toInstant()

    override fun compareTo(other: TradingDay) = compareValuesBy(this, other, { it.year }, { it.month }, { it.day })

    companion object {
        private val names = listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")
        private val months = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")

        fun at(now: Instant = Clock.now): TradingDay {
            val there = ZonedDateTime.ofInstant(now, newYork)
            var date = there.toLocalDate()
            if (there.hour >= 18) date = date.plusDays(1)
            while (date.dayOfWeek == DayOfWeek.SATURDAY || date.dayOfWeek == DayOfWeek.SUNDAY) date = date.plusDays(1)
            return TradingDay(date)
        }
    }
}

// How numbers are said

val Int.dollars: String
    get() = toLong().dollars
val Long.dollars: String
    get() = "$" + String.format(Locale.US, "%,d", this)
/** "+$220", "−$150", "$0" */
val Int.signedDollars: String
    get() = if (this == 0) "$0" else (if (this > 0) "+" else "−") + abs(this).dollars
/** Dollars that may be below zero: a funded account can start at $0 and go under. */
val Int.balance: String
    get() = if (this < 0) "−" + abs(this).dollars else dollars
val Int.times: String
    get() =
        when (this) {
            1 -> "once"
            2 -> "twice"
            else -> "$this times"
        }

fun Int.of(one: String) = "$this ${if (this == 1) one else one + "s"}"

package com.asheesh8.tradejournal.navigation

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.shared.Symbol
import kotlinx.serialization.Serializable

/** The tabs, in order. This is the only list of them. */
enum class Tab(
    val title: String,
    val symbol: Symbol,
    /** Needs ThePit's server. */
    val shared: Boolean = false,
) {
    Today("Today", Symbol.Home),
    Journal("Journal", Symbol.Book),
    Accounts("Accounts", Symbol.Wallet),
    Floor("Floor", Symbol.People, shared = true),
    Chats("Chats", Symbol.Chats, shared = true),
}

/** The parts of Journal, in order. */
enum class JournalPart(val title: String) {
    Trades("Trades"),
    Days("Days"),
    Strategies("Strategies"),
}

enum class Kind(val label: String) {
    Lost("lost money"),
    Made("made money"),
    Even("broke even"),
}

@Serializable
sealed interface Page {
    @Serializable data object Tabs : Page

    @Serializable data object CheckingIn : Page

    @Serializable data class Logging(val kind: Kind?) : Page

    @Serializable data class OneTrade(val id: String) : Page

    @Serializable data class Close(val day: TradingDay) : Page

    @Serializable data class Week(val week: TradingDay) : Page

    @Serializable data class Day(val day: TradingDay) : Page

    @Serializable data class OneAccount(val id: String) : Page

    @Serializable data object AddAccount : Page

    @Serializable data class Balance(val id: String) : Page

    @Serializable data class Rules(val id: String) : Page

    @Serializable data class Entry(val kind: MoneyKind) : Page

    /** The check-in signed for a day. */
    @Serializable data class Signed(val day: TradingDay) : Page

    /** How they slept and felt that morning. */
    @Serializable data class Feelings(val day: TradingDay) : Page

    @Serializable data class DayTrades(val day: TradingDay) : Page

    /** What was written at a day's close. */
    @Serializable data class DayClose(val day: TradingDay) : Page

    /** A month added up. Any day of it will do. */
    @Serializable data class MonthNumbers(val day: TradingDay) : Page

    /** Choosing which trades Journal shows. */
    @Serializable data object ShowOnly : Page

    @Serializable data class TradeDetails(val id: String) : Page

    /** Prices and risk, added to a trade afterwards. */
    @Serializable data class TradePrices(val id: String) : Page

    /** Choosing the account of one trade. */
    @Serializable data class AccountOfTrade(val id: String) : Page

    /** Choosing an account for every trade whose own was removed. */
    @Serializable data object TradesWithoutAccount : Page

    /** Which strategy a trade was of. */
    @Serializable data class LinkTrade(val id: String) : Page

    @Serializable data object WriteStrategy : Page

    @Serializable data class OneStrategy(val id: String) : Page

    /** The lines that aren't needed in the moment. */
    @Serializable data class RestOfStrategy(val id: String) : Page

    @Serializable data class RenameStrategy(val id: String) : Page

    @Serializable data class EditLine(val id: String, val line: StrategyLine) : Page

    /** Choosing which line to add. */
    @Serializable data class AddLine(val id: String) : Page

    @Serializable data class StrategyPicture(val id: String) : Page

    /** A strategy's trades and tests. */
    @Serializable data class StrategyRecord(val id: String) : Page

    @Serializable data class Testing(val id: String) : Page

    @Serializable data class OneTest(val id: String) : Page

    @Serializable data class WriteUpTests(val id: String) : Page

    /** What a strategy's tests taught. */
    @Serializable data class Taught(val id: String) : Page

    @Serializable data object SharedStrategies : Page

    /** What one person on the Floor shares. */
    @Serializable data class PersonStrategies(val id: String, val name: String) : Page

    @Serializable data class SharedStrategy(val id: String) : Page

    @Serializable data class ReportStrategy(val id: String, val by: String, val name: String) : Page

    /** Asking Pit Boss about a trade or a day, and what it said. */
    @Serializable data class Boss(val subject: BossSubject) : Page

    /** One reason in an answer, or the words it was about. */
    @Serializable data class BossDetail(val subject: BossSubject, val label: String) : Page

    @Serializable data object BossSettings : Page

    @Serializable data class LimitMoves(val id: String) : Page

    @Serializable data object FeesAndPayouts : Page

    @Serializable data object News : Page

    @Serializable data object NewsDates : Page

    @Serializable data object Me : Page

    @Serializable data object Settings : Page

    /** What others did that is about me. */
    @Serializable data object Notices : Page

    /** What may interrupt me. */
    @Serializable data object Interruptions : Page

    /** One week in limits kept. The latest one when it isn't said. */
    @Serializable data class TheWeek(val week: TradingDay? = null) : Page

    @Serializable data object WhatTheySay : Page

    @Serializable data object HabitChoice : Page

    @Serializable data object Learn : Page

    @Serializable data object About : Page

    /** What is kept about the trader: their ThePit account, and what is on this phone. */
    @Serializable data object AccountAndData : Page

    @Serializable data object PrivacyAndHelp : Page

    @Serializable data object BlockedPeople : Page

    @Serializable data object CommunityNeeds : Page

    /** Why this trader trades, in their own words. */
    @Serializable data object WhyITrade : Page

    @Serializable data object Badges : Page

    @Serializable data object ThePitAccount : Page

    @Serializable data object Pinned : Page

    @Serializable data class WebsiteTrade(val id: String) : Page
}

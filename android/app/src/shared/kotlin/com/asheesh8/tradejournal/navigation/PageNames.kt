package com.asheesh8.tradejournal.navigation

import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.rules.of

/** What the page behind the open one is called. */
val Pit.nameBehind: String
    get() = (page as? Page.PersonStrategies)?.name ?: nameOf(pageBehind)

/** What the open page is called, for a call that lies over it. */
val Pit.nameHere: String
    get() = floor.top?.takeIf { page == Page.Tabs }?.let(floor::name) ?: nameOf(page)

private fun Pit.nameOf(page: Page): String =
    when (page) {
        is Page.Day -> page.day.name
        is Page.DayTrades -> "${ledger.trades(page.day).size.of("trade")}"
        is Page.Signed -> "My plan"
        is Page.MonthNumbers -> "Numbers"
        is Page.LimitMoves -> "Its limit"
        Page.News -> "News"
        Page.FeesAndPayouts -> "Fees"
        is Page.OneTrade -> "Trade"
        is Page.OneAccount -> ledger.account(page.id)?.name ?: "Account"
        is Page.TheWeek -> "The week"
        Page.Me -> "My page"
        Page.Settings -> "Settings"
        Page.Notices -> "Notices"
        Page.AccountAndData -> "My account and data"
        is Page.OneStrategy -> playbook.findStrategy(page.id)?.name ?: "Strategy"
        is Page.RestOfStrategy -> "The rest of it"
        is Page.StrategyRecord -> "Trades and tests"
        is Page.Boss -> "Pit Boss"
        Page.SharedStrategies -> "Shared by others"
        is Page.PersonStrategies -> "Strategies"
        is Page.TradeDetails -> "More"
        Page.Tabs -> if (tab == Tab.Journal && part == JournalPart.Strategies) part.title else tab.title
        else -> tab.title
    }

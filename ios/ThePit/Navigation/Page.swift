import SwiftUI

/// The names at the bottom, left to right.
enum Tab: String, CaseIterable {
    case today = "Today"
    case journal = "Journal"
    case accounts = "Accounts"
    case floor = "Floor"
    case chats = "Chats"
}

/// The names under Journal. Each is a page of its own.
enum JournalPart: String, CaseIterable {
    case trades = "Trades"
    case days = "Days"
    case strategies = "Strategies"
}

enum Page: Equatable {
    case tabs, checkIn, plan
    case log(LogView.Kind?)
    case showOnly
    case trade(UUID)
    case moreOfTrade(UUID)
    case details(UUID)
    case close(TradingDay)
    /// The month in numbers, the week's days, and finishing a week.
    case monthInNumbers(TradingDay)
    case thisWeek
    case week(TradingDay)
    /// One day, and the pages that open from it.
    case day(TradingDay)
    case dayTrades(TradingDay)
    case signed(TradingDay)
    case closed(TradingDay)
    /// Choosing the account of one trade, or of every trade whose account was removed.
    case accountOfTrade(UUID)
    case tradesWithoutAccount
    case account(UUID)
    case addAccount
    case balance(UUID)
    case rules(UUID)
    case money
    case entry(Money.Kind)
    case playbook(PlaybookPage)
    case settings, habit, learn, accountAndData, privacyAndHelp, about, sync, pinned, blocked
    case market, newsList
    case websiteTrade(UUID)
    case notices
    /// What may interrupt me, opened from Notices or from Settings.
    case alerts(fromNotices: Bool)
    case boss(PitBoss.Subject)
    case bossSettings
    case whyITrade, badges, communityNeeds
}

extension Tab {
    var symbol: Symbol {
        switch self {
        case .today: .today
        case .journal: .journal
        case .accounts: .accounts
        case .floor: .floor
        case .chats: .chats
        }
    }
}

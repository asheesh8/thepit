import Foundation

/// Where Back goes from the pages that open from more than one place.
struct WaysBack: Equatable {
    /// The account page opens from My account and data, Pit Boss and an empty journal.
    private(set) var fromAccount = Page.accountAndData
    /// News and sessions opens from Today, My plan and Settings.
    private(set) var fromNews = Page.tabs
    /// A day opens from the month or from the week.
    private(set) var fromDay = Page.tabs
    /// A trade opens from a tab's list, from one day's, or from Trades and tests.
    private(set) var fromTrade = Page.tabs
    /// Learn to journal opens from Settings and from an empty Days.
    private(set) var fromLearn = Page.settings

    /// Remembers the page being left. Coming back to one of these from a page of its own changes nothing, so the
    /// trader never goes round in circles.
    mutating func leave(_ page: Page, for newPage: Page) {
        switch (newPage, page) {
        case (.sync, _): fromAccount = page
        case (.market, .newsList): break
        case (.market, _): fromNews = page
        case (.day, .tabs), (.day, .thisWeek): fromDay = page
        case (.trade, .tabs), (.trade, .dayTrades), (.trade, .playbook): fromTrade = page
        case (.learn, _): fromLearn = page
        default: break
        }
    }
}

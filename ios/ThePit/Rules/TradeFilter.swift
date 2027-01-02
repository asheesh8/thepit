import Foundation

/// Which trades to show. Anything left empty shows all of them. It isn't saved: the app always opens on every trade.
struct TradeFilter: Equatable {
    var inPlan: Bool?
    /// Trades put on while this session was open. In the overlap, London and New York both count.
    var session: Session?
    var strategy: UUID?
    var account: UUID?

    var isOn: Bool { self != TradeFilter() }

    func shows(_ trade: Trade) -> Bool {
        if let inPlan, trade.inPlan != inPlan { return false }
        if let session, session.openHours(at: trade.at) == nil { return false }
        if let strategy, trade.strategy != strategy { return false }
        if let account, trade.account != account { return false }
        return true
    }

    static func planWords(_ inPlan: Bool) -> String { inPlan ? "In my plan" : "Not in my plan" }
}

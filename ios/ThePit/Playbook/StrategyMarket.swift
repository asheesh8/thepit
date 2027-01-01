import Foundation

extension Strategy {
    /// The market this strategy is for, when it is for one. A micro and its full size count as the same.
    /// What the trader wrote decides. If they wrote nothing, it is the one market they have traded or tested it on.
    func onlyMarket(tradedOn used: [String]) -> String? {
        let written = words[.market] ?? ""
        if written.isEmpty { return Strategy.single(used) }
        let names = written.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return Strategy.single(names.filter { MarketFamily(market: $0) != nil })
    }

    /// The first of these if they all follow the same thing, such as MNQ and NQ.
    private static func single(_ markets: [String]) -> String? {
        guard let first = markets.first else { return nil }
        let family = MarketFamily(market: first)
        let allSame = markets.allSatisfy { market in
            family == nil ? market == first : MarketFamily(market: market) == family
        }
        return allSame ? first : nil
    }
}

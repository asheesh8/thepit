import SwiftUI

/// Every trade, newest first. Yes needs no words: only what wasn't in the plan is named.
struct TradeListView: View {
    @Environment(Pit.self) private var pit

    private struct Group: Identifiable {
        let day: TradingDay
        let trades: [Trade]
        /// Trades written on the website, under the ones logged here on the same day.
        let website: [Website.Entry]
        var id: TradingDay { day }
    }

    private var groups: [Group] {
        let here = Dictionary(grouping: pit.ledger.book.trades, by: \.day)
        let there = Dictionary(grouping: pit.sync.website.trades(besides: pit.ledger.book.trades), by: \.day)
        return Set(here.keys).union(there.keys).sorted(by: >).map { day in
            Group(day: day, trades: (here[day] ?? []).reversed(), website: there[day] ?? [])
        }
    }

    var body: some View {
        let groups = groups
        Screen {
            JournalTitle {}
        } content: {
            if groups.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(groups) { group in
                            header(group.day)
                            block(group)
                        }
                    }
                    .padding(.bottom, 16)
                }
                .background(Color.ground)
            }
        } panel: {
            BottomAction(label: "Log a trade") { pit.page = .log(nil) }
            Rule(faint: true)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 22) {
            Words([.app("I haven’t"), .mine("logged a trade"), .app("yet.")], size: 72)
            Words([.app("It takes about ten seconds: how much, which way, and whether it was in my plan.")], size: 26)
            BringWebsiteTrades().padding(.horizontal, -12)
        }
        .padding(.leading, 24).padding(.trailing, 20)
    }

    private func header(_ day: TradingDay) -> some View {
        let broke = pit.ledger.closing(day).map { !$0.keptLimits } ?? false
        return HStack {
            Text(name(day))
            Spacer(minLength: 12)
            if broke { Text("Broke my limits") }
        }
        .font(.pitLabel(15)).foregroundStyle(Color.soft)
        .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 7)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func name(_ day: TradingDay) -> String {
        if day == pit.day { return "Today" }
        return pit.day.week.contains(day) ? day.name : "\(day.name), \(day.short)"
    }

    private func block(_ group: Group) -> some View {
        Block {
            ForEach(group.trades) { trade in
                if trade.id != group.trades.first?.id { Hair() }
                TradeRow(trade: trade) { pit.page = .trade(trade.id) }
            }
            ForEach(group.website) { entry in
                if !group.trades.isEmpty || entry.id != group.website.first?.id { Hair() }
                WebsiteRow(entry: entry) { pit.page = .websiteTrade(entry.id) }
            }
        }
    }
}

/// One trade in a block: its market, which way, the reason when it wasn't in the plan, and the result.
struct TradeRow: View {
    let trade: Trade
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            ResultRow(
                market: trade.market,
                name: trade.name,
                note: trade.inPlan ? "In my plan" : (trade.tag?.label ?? "not in my plan").capitalizedFirst,
                warns: !trade.inPlan,
                result: trade.result.signedDollars
            )
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trade.sentence.map(\.text).joined(separator: " "))
        .accessibilityAddTraits(.isButton)
    }
}

/// How a row with a dollar amount is laid out. The amount goes under the words at the largest text sizes.
struct ResultRow: View {
    /// Shows this market's tile. Leave it out for a fee or a payout.
    var market: String?
    let name: String
    let note: String
    var warns = false
    let result: String
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 12) {
            if let market { MarketTile(market: market) }
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.pitButton(18)).lineLimit(isLarge ? 2 : 1).minimumScaleFactor(0.8)
                    Text(note).font(.pitLabel(15)).foregroundStyle(warns ? Color.mark : .soft)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(result).font(.pitButton(20)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }
}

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
            JournalTitle()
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
            Text(name(day)).foregroundStyle(Color.soft)
            Spacer(minLength: 12)
            if broke { Text("Broke my limits").foregroundStyle(Color.mark) }
        }
        .font(.pitLabel(15))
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

/// One trade in a block: the result, which way, and the reason when it wasn't in the plan.
struct TradeRow: View {
    let trade: Trade
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            TradeRowParts(
                result: trade.result.signedDollars,
                what: "\(trade.side.rawValue.capitalized) \(trade.market)",
                aside: trade.inPlan ? nil : trade.tag?.label ?? "not in my plan",
                warns: true
            )
            .modifier(Marked(on: !trade.inPlan))
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trade.sentence.map(\.text).joined(separator: " "))
        .accessibilityAddTraits(.isButton)
    }
}

/// How a trade's row is laid out. One under the other at the largest text sizes.
struct TradeRowParts: View {
    let result: String
    let what: String
    var aside: String?
    var warns = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 0))
        HStack(spacing: 10) {
            layout {
                Text(result).font(.pitButton(19)).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: isLarge ? nil : 100, alignment: .leading)
                Text(what).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let aside {
                    Text(aside).font(.pitLabel(16)).foregroundStyle(warns ? Color.mark : .soft)
                        .lineLimit(2).multilineTextAlignment(isLarge ? .leading : .trailing)
                }
            }
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

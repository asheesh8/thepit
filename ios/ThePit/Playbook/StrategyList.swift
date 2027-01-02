import SwiftUI

/// Strategies, under Journal: one line for each, the last one used first.
struct StrategyList: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let strategies = pit.playbook.picks(pit.store.signed).compactMap { pit.playbook.strategy($0.id) }
        PlaybookGround {
            PlaybookTrouble()
            if strategies.isEmpty {
                PlaybookWords(
                    title: "No strategies yet",
                    text: "Write down what you wait for, where you get in and where you’re wrong. "
                        + "Then it’s there to pick when you check in."
                )
            } else {
                Block {
                    ForEach(strategies) { strategy in
                        row(strategy)
                        if strategy.id != strategies.last?.id { Hair() }
                    }
                }
            }
            if pit.sync.isOn {
                Block { BlockRow(name: "See what others trade") { pit.open(.others) } }
            }
        }
    }

    private func row(_ strategy: Strategy) -> some View {
        let trades = pit.ledger.book.trades.filter { $0.strategy == strategy.id }
        let score = Score(trades)
        let record = score.all == 0 ? "Not traded yet" : "\(score.won) of \(score.all) made money"
        let tested = pit.playbook.tests(of: strategy.id).map(\.market)
        let market = strategy.onlyMarket(tradedOn: trades.map(\.market) + tested)
        return Button {
            pit.open(.strategy(strategy.id))
        } label: {
            HStack(spacing: 12) {
                if let market { MarketTile(market: market) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(strategy.name).font(.pitButton(20)).tracking(-0.3)
                    Text(record).font(.pitLabel(15)).foregroundStyle(Color.soft)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

struct WriteAStrategy: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        BottomAction(label: "Write a strategy") { pit.open(.write) }
        Rule(faint: true)
    }
}

/// The phone couldn't write the last change down.
struct PlaybookTrouble: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if pit.playbook.saveFailed {
            Button {
                pit.playbook.save()
            } label: {
                Text("This iPhone is full or locked, so the last thing you wrote isn’t saved. Tap to try again.")
                    .font(.pitLabel(16))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(Color.panelInk)
            .background(Color.panel)
        }
    }
}

import SwiftUI

/// How a strategy has done: what its tests taught, the tests themselves, and the real trades.
struct RecordPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        let trades = pit.ledger.book.trades.filter { $0.strategy == id }.sorted { $0.at > $1.at }
        let tests = pit.playbook.tests(of: id)
        let writeUps = pit.playbook.writeUps(of: id).count
        Screen {
            BackBar(to: pit.playbook.strategy(id)?.name ?? "Strategy", back: { pit.open(.strategy(id)) }) {}
            PlaybookTitle(name: "Trades and tests")
        } content: {
            PlaybookGround {
                if trades.isEmpty && tests.isEmpty {
                    PlaybookWords(
                        title: "Nothing here yet",
                        text: "Tests show up here, and so do trades taken on days I wait for this one."
                    )
                }
                if writeUps > 0 {
                    Block { BlockRow(name: "What the tests taught me", value: "\(writeUps)") { pit.open(.taught(id)) } }
                }
                if !tests.isEmpty { results(of: tests) }
                if !trades.isEmpty { list(trades) }
            }
        } panel: {
            if !tests.isEmpty {
                HStack { PanelButton(label: "Write up the tests") { pit.open(.writeUp(id)) } }.padding(.bottom, 4)
            }
        }
    }

    // MARK: Tests

    @ViewBuilder private func results(of tests: [TestTrade]) -> some View {
        let score = Score(tests)
        BlockTitle(title: score.all.of("test"), note: "\(score.won) won, \(score.sum)")
        Block {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(tests) { test in box(test) }
            }
            .padding(14)
        }
        if score.all < Score.enough {
            PlaybookNote(text: "Under \(Score.enough) tests, luck does most of the talking.")
        }
    }

    private func box(_ test: TestTrade) -> some View {
        Button { pit.open(.test(test.id)) } label: {
            Text(test.short)
                .font(.pitBold(16))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
                // A note on it shows as a line along the bottom.
                .overlay(alignment: .bottom) { if !test.note.isEmpty { Color.ink.frame(height: 3) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel("Test, \(test.short), \(test.side.rawValue) \(test.market)")
    }

    // MARK: Trades

    @ViewBuilder private func list(_ trades: [Trade]) -> some View {
        let won = Score(trades).won
        BlockTitle(title: trades.count.of("trade"), note: "\(won) made money")
        Block {
            LazyVStack(spacing: 0) {
                ForEach(trades) { trade in
                    row(trade)
                    if trade.id != trades.last?.id { Hair() }
                }
            }
        }
    }

    private func row(_ trade: Trade) -> some View {
        Button { pit.page = .trade(trade.id) } label: {
            HStack(spacing: 12) {
                MarketTile(market: trade.market)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(trade.side.rawValue.capitalized) \(trade.market)").font(.pitButton(18)).tracking(-0.2)
                    Text("\(reason(trade)), \(trade.day.short)")
                        .font(.pitLabel(14))
                        .foregroundStyle(trade.inPlan ? Color.soft : .mark)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(trade.result.signedDollars).font(.pitButton(18)).tracking(-0.2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .modifier(Marked(on: !trade.inPlan))
    }

    /// "In my plan", or what went wrong: "Chased it".
    private func reason(_ trade: Trade) -> String {
        if trade.inPlan { return "In my plan" }
        guard let label = trade.tag?.label else { return "Not in my plan" }
        return label.prefix(1).uppercased() + label.dropFirst()
    }
}

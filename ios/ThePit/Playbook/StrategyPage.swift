import SwiftUI

extension Strategy.Line {
    /// The lines that are needed in the moment. They stand on the strategy's own page, the others one tap away.
    static let inTheMoment: [Strategy.Line] = [.setup, .entry, .stop, .target]
}

/// One strategy: what to wait for, where to get in, and where it is wrong.
struct StrategyPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var isRemoving = false
    @State private var isSharing = false

    var body: some View {
        if let strategy = pit.playbook.strategy(id) {
            Screen {
                BackBar(to: "Strategies", back: { pit.show(.strategies) }) { menu }
                PlaybookTitle(name: strategy.name, note: strategy.shared ? "Shared with other traders" : "")
            } content: {
                PlaybookGround {
                    PlaybookTrouble()
                    StrategyLines(
                        strategy: strategy,
                        lines: strategy.written.filter { Strategy.Line.inTheMoment.contains($0) }
                    )
                    Block {
                        BlockRow(name: "The rest of it") { pit.open(.rest(id)) }
                        if !record.isEmpty {
                            Hair()
                            BlockRow(name: record) { pit.open(.record(id)) }
                        }
                    }
                }
            } panel: {
                buttons(strategy)
            }
            .confirmationDialog("Remove \(strategy.name)?", isPresented: $isRemoving, titleVisibility: .visible) {
                Button("Remove it", role: .destructive, action: remove)
            } message: {
                Text("Its tests and write-ups go too. Real trades stay in my log.")
            }
            .confirmationDialog("Share \(strategy.name)?", isPresented: $isSharing, titleVisibility: .visible) {
                Button("Share these lines") { share(true) }
            } message: {
                Text(
                    "Anyone on \(Bundle.main.appName) can read these lines and copy them. "
                        + "My trades, tests and counts stay private."
                )
            }
        } else {
            Color.paper.onAppear { pit.show(.strategies) }
        }
    }

    /// "14 trades, 32 tests", or only the one there is.
    private var record: String {
        let trades = pit.ledger.book.trades.filter { $0.strategy == id }.count
        let tests = pit.playbook.tests(of: id).count
        var parts: [String] = []
        if trades > 0 { parts.append(trades.of("trade")) }
        if tests > 0 { parts.append(tests.of("test")) }
        return parts.joined(separator: ", ")
    }

    private var menu: some View {
        MoreMenu {
            Button("Make a picture") { pit.open(.picture(id)) }
            Button("Rename") { pit.open(.rename(id)) }
            Button("Remove", role: .destructive) { isRemoving = true }
        }
    }

    private func buttons(_ strategy: Strategy) -> some View {
        HStack(spacing: 10) {
            PanelButton(label: "Test it") { pit.open(.testing(id)) }
            if strategy.shared {
                PanelButton(label: "Stop sharing", filled: false) { share(false) }
            } else if pit.sync.isOn {
                PanelButton(label: "Share it", filled: false) { isSharing = true }
            }
        }
        .padding(.bottom, 4)
    }

    private func share(_ shared: Bool) {
        pit.playbook.edit(id) { $0.shared = shared }
    }

    private func remove() {
        pit.playbook.remove(strategy: id)
        pit.show(.strategies)
    }
}

/// The lines that matter before or after the trade: risk, markets, notes, and anything not written yet.
struct RestOfStrategyPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        if let strategy = pit.playbook.strategy(id) {
            Screen {
                BackBar(to: strategy.name, back: { pit.open(.strategy(id)) }) {}
                PlaybookTitle(name: "The rest of it")
            } content: {
                PlaybookGround {
                    PlaybookTrouble()
                    StrategyLines(
                        strategy: strategy,
                        lines: strategy.written.filter { !Strategy.Line.inTheMoment.contains($0) }
                    )
                    if strategy.written.count < Strategy.Line.allCases.count {
                        Block { BlockRow(name: "Add a line") { pit.open(.lines(id)) } }
                    }
                }
            } panel: {
            }
        } else {
            Color.paper.onAppear { pit.show(.strategies) }
        }
    }
}

/// Written lines in one block. A tap changes one.
private struct StrategyLines: View {
    let strategy: Strategy
    let lines: [Strategy.Line]
    @Environment(Pit.self) private var pit

    var body: some View {
        if !lines.isEmpty {
            Block {
                ForEach(lines, id: \.self) { line in
                    BlockRow(name: line.start, value: strategy.words[line] ?? "", style: .over) {
                        pit.open(.line(strategy.id, line))
                    }
                    if line != lines.last { Hair() }
                }
            }
        }
    }
}

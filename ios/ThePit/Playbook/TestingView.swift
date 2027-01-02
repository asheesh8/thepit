import SwiftUI

/// Scrolling back through old charts: one tap for each trade, kept apart from real ones.
struct TestingPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    private enum Step { case board, side, market, otherMarket, risk, amount }
    @State private var step: Step?
    @State private var market = ""
    @State private var digits = ""

    private var desk: Playbook.Desk? { pit.playbook.book.desks?[id] }
    private var strategy: Strategy? { pit.playbook.strategy(id) }

    var body: some View {
        let name = strategy?.name ?? ""
        switch step ?? (desk == nil ? .market : .board) {
        case .board: board(name)
        case .side:
            Asking(left: name, cancel: leave, phrases: [.app("I’m testing it"), .blank], largest: 84) {
                Tray(question: "Which way?") {
                    Answer(label: "long", size: 40, height: 62) { change(to: .long) }
                    Answer(label: "short", size: 40, height: 62) { change(to: .short) }
                    Answer(label: "on another chart, or with another 1R", size: 24, height: 52) {
                        digits = ""
                        go(.market)
                    }
                }
            }
        case .market, .otherMarket:
            Asking(
                left: name,
                cancel: leave,
                phrases: [.app("I’m testing"), .mine(name), .app("on"), .blank],
                largest: 64
            ) {
                if step == .otherMarket {
                    Tray(question: "Which market?") {
                        Line(label: "Symbol", text: $market, limit: 8, done: useMarket).textInputAutocapitalization(
                            .characters
                        ).autocorrectionDisabled()
                        Main(label: "Next", action: useMarket).disabled(
                            market.trimmingCharacters(in: .whitespaces).isEmpty
                        ).padding(.vertical, 12)
                    }
                } else {
                    Tray(question: "On which chart?") {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)],
                            spacing: 0
                        ) {
                            ForEach(Trade.markets, id: \.self) { name in
                                Answer(label: name, size: 40, height: 62) {
                                    market = name
                                    go(.risk)
                                }
                            }
                            Answer(label: "Other", size: 40, height: 62) {
                                market = ""
                                go(.otherMarket)
                            }
                        }
                    }
                }
            }
        case .risk:
            Asking(
                left: name,
                back: { go(.market) },
                cancel: leave,
                phrases: [
                    .app("On"), .mine(market), .app("I risk"), number.map { .mine($0.dollars) } ?? .blank,
                    .app("a trade."),
                ],
                largest: 76
            ) {
                Tray(question: "That’s 1R. A trade that makes twice as much is 2R.") {
                    Keypad(digits: $digits)
                    Main(label: number.map { "Risk \($0.dollars)" } ?? "How much?") {
                        pit.playbook.set(desk: .init(market: market, side: desk?.side ?? .long, risk: number!), for: id)
                        digits = ""
                        go(.board)
                    }
                    .disabled(number == nil).padding(.vertical, 8)
                }
            }
        case .amount:
            Asking(
                left: name,
                back: {
                    digits = ""
                    go(.board)
                },
                cancel: leave,
                phrases: [.app("It moved"), number.map { .mine($0.dollars) } ?? .blank],
                largest: 84
            ) {
                Tray {
                    Keypad(digits: $digits)
                    HStack(spacing: 12) {
                        Main(label: "Lost it") { other(-1) }
                        Main(label: "Made it") { other(1) }
                    }
                    .disabled(number == nil).padding(.vertical, 8)
                }
            }
        }
    }

    private var number: Int? { Int(digits).flatMap { $0 > 0 ? $0 : nil } }
    /// From one question to the next the words move. The board is a page of its own.
    private func go(_ next: Step) {
        let board = desk != nil && (step == nil || step == .board)
        if board || next == .board { pit.motion.cross() } else { pit.motion.move() }
        step = next
    }
    private func leave() {
        if desk == nil || step == nil || step == .board {
            pit.open(.strategy(id))
        } else {
            digits = ""
            go(.board)
        }
    }
    private func useMarket() {
        market = market.trimmingCharacters(in: .whitespaces).uppercased()
        if !market.isEmpty { go(.risk) }
    }
    private func other(_ sign: Double) {
        pit.playbook.log(dollars: sign * Double(number!), for: id)
        digits = ""
        go(.board)
    }

    private func change(to side: Trade.Side) {
        guard var changed = desk else { return }
        changed.side = side
        pit.playbook.set(desk: changed, for: id)
        go(.board)
    }

    // MARK: The board

    private func board(_ name: String) -> some View {
        let tests = pit.playbook.tests(of: id)
        return GeometryReader { screen in
            VStack(spacing: 0) {
                BackBar(to: name, back: { pit.open(.strategy(id)) }) {
                    Button("Undo") { undo(tests) }
                        .buttonStyle(Reach(.trailing))
                        .disabled(tests.isEmpty)
                        .opacity(tests.isEmpty ? 0.4 : 1)
                }
                TestingResult(tests: tests)
                if let desk { buttons(desk) }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
        .sensoryFeedback(.selection, trigger: tests.count)
    }

    private func buttons(_ desk: Playbook.Desk) -> some View {
        Tray(question: "What did the next one do?") {
            AnswerGrid(rows: [
                [result("Lost 1R", -1), result("Even", 0), result("Made 1R", 1)],
                [result("Made 2R", 2), result("Made 3R", 3), otherResult],
            ])
            Button {
                change(desk)
            } label: {
                HStack(spacing: 12) {
                    MarketTile(market: desk.market, size: 28)
                    Text("\(desk.side.rawValue.capitalized) \(desk.market), 1R is \(desk.risk.dollars)")
                    Spacer(minLength: 0)
                    Text("Change").underline()
                }
                .font(.pitLabel(17))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
        }
    }

    private var otherResult: AnswerGrid.Choice {
        AnswerGrid.Choice(label: "Other") {
            digits = ""
            go(.amount)
        }
    }

    private func result(_ label: String, _ multiple: Double) -> AnswerGrid.Choice {
        AnswerGrid.Choice(label: label) { pit.playbook.log(multiple, for: id) }
    }

    private func change(_ desk: Playbook.Desk) {
        market = desk.market
        go(.side)
    }

    private func undo(_ tests: [TestTrade]) {
        guard let last = tests.first else { return }
        pit.playbook.remove(test: last.id)
    }
}

/// What the tests add up to so far, as the one thing on the page.
private struct TestingResult: View {
    let tests: [TestTrade]
    @Environment(\.pitWidth) private var width

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BigNumber(text: tests.isEmpty ? "0R" : Score(tests).sum, size: 112, width: width)
            if tests.isEmpty {
                Words([.app("Scroll an old chart back until you find the setup.")], size: 23)
            } else {
                Words([.app("after"), .mine(tests.count.of("test")), .app("on old charts")], size: 23)
            }
            Spacer(minLength: 0)
        }
        .contentTransition(.opacity)
        // A tap changes the number, so it fades instead of snapping.
        .animation(.easeOut(duration: 0.25), value: tests.count)
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(Arrives(part: .page))
    }
}

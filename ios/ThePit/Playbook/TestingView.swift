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

extension TestTrade {
    /// "+2R", "−1R", "0R", or dollars when nobody said what was risked.
    var short: String {
        guard let multiple else { return result.map { Int($0.rounded()).signedDollars } ?? "no result" }
        return (multiple > 0 ? "+" : multiple < 0 ? "−" : "") + abs(multiple).inR
    }
}

/// One test, with room for what it taught.
struct TestPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var note: String?

    var body: some View {
        if let test = pit.playbook.book.tests.first(where: { $0.id == id }) {
            Screen {
                BackBar(to: "Trades and tests", back: { leave(test) }) {
                    MoreMenu {
                        Button("Remove", role: .destructive) {
                            leave(test)
                            pit.playbook.remove(test: id)
                        }
                    }
                }
                PlaybookTitle(name: "One test", note: "On an old chart. It isn’t in my log.")
            } content: {
                PlaybookGround {
                    Block {
                        FactsRow(facts(test))
                        if note == nil {
                            Hair()
                            if test.note.isEmpty {
                                BlockRow(name: "Note", value: "Add") { note = "" }
                            } else {
                                BlockRow(name: "Note", value: test.note, style: .over) { note = test.note }
                            }
                        }
                    }
                }
            } panel: {
                if note != nil {
                    Typing(
                        label: "What did it teach me?",
                        text: Binding {
                            note ?? ""
                        } set: {
                            note = $0
                        }
                    )
                    Main(label: "Keep the note", carries: false) {
                        pit.playbook.edit(test: id) {
                            $0.note = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        note = nil
                    }
                    .padding(.vertical, 12)
                    Rule(faint: true)
                }
            }
        } else {
            Color.paper.onAppear { pit.show(.strategies) }
        }
    }

    private func facts(_ test: TestTrade) -> [Fact] {
        let dollars = test.result.map { Int($0.rounded()).signedDollars }
        return [
            Fact(name: "Result", value: test.short),
            Fact(name: "Trade", value: "\(test.side.rawValue.capitalized) \(test.market)"),
            Fact(name: "In dollars", value: dollars ?? "–"),
        ]
    }

    private func leave(_ test: TestTrade) {
        if let id = test.strategy { pit.open(.record(id)) } else { pit.show(.strategies) }
    }
}

// MARK: Write-ups

/// What a run of tests showed: one thing seen, one thing learned, one thing to carry on with.
struct WriteUpPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var step = 0
    @State private var texts = ["", "", ""]

    private let starts = ["I saw", "It taught me", "Next time I’ll"]
    private let questions = [
        "What kept showing up?", "What do I know now that I didn’t?", "One thing to carry into the next run.",
    ]
    private let ideas = [
        ["it works best after a sweep", "most losers came late in the session", "I’d have skipped half of these"],
        ["wait for the close", "the first try is the good one", "it needs room to the next level"],
        ["only take it in the first hour", "test 20 more before I trade it", "write down the ones I skip"],
    ]

    private var typed: String { texts[step].trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let count = pit.playbook.fresh(id).count
        let before = (0..<step).flatMap { i -> [Phrase] in
            texts[i].isEmpty ? [] : [.app(starts[i]), .mine(texts[i].ended)]
        }
        Asking(
            left: pit.playbook.strategy(id)?.name ?? "",
            back: step == 0
                ? nil
                : {
                    pit.motion.move()
                    step -= 1
                },
            cancel: { pit.open(.record(id)) },
            phrases: [.app("In"), .mine(count.of("test"))] + before + [.app(starts[step]), .blank],
            largest: step == 0 ? 76 : 46
        ) {
            Tray(question: questions[step]) {
                Typing(label: "In my words", text: $texts[step], ideas: ideas[step]).id(step)
                HStack(spacing: 20) {
                    Main(label: step == 2 ? "That’s it" : "Next", carries: false) {
                        texts[step] = typed
                        next(count)
                    }.disabled(typed.isEmpty)
                    if step > 0 {
                        Plain(label: "Skip") {
                            texts[step] = ""
                            next(count)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func next(_ count: Int) {
        if step < 2 {
            pit.motion.move()
            step += 1
            return
        }
        pit.playbook.put(
            WriteUp(
                strategy: id,
                title: "\(count.of("test")), \(pit.day.short)",
                body: texts[0],
                tests: count,
                lesson: texts[1],
                next: texts[2]
            )
        )
        pit.open(.taught(id))
    }
}

/// What a strategy's tests showed, newest first.
struct TaughtPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    var body: some View {
        Screen {
            BackBar(to: "Trades and tests", back: { pit.open(.record(id)) }) {}
            PlaybookTitle(name: "What the tests taught me")
        } content: {
            PlaybookGround { ForEach(pit.playbook.writeUps(of: id)) { WriteUpRow(writeUp: $0) } }
        } panel: {
            HStack { PanelButton(label: "Test it") { pit.open(.testing(id)) } }.padding(.bottom, 4)
        }
    }
}

/// One write-up. What they said they'd do next can be ticked off.
struct WriteUpRow: View {
    let writeUp: WriteUp
    @Environment(Pit.self) private var pit
    @State private var removing = false
    @State private var sharing = false

    var body: some View {
        Block {
            HStack {
                Text(writeUp.title + (writeUp.shared ? ", shared" : "")).font(.pitLabel(15)).foregroundStyle(Color.soft)
                    .lineLimit(2)
                Spacer()
                MoreMenu {
                    if pit.sync.isOn || writeUp.shared {
                        Button(writeUp.shared ? "Stop sharing" : "Share") {
                            if writeUp.shared { share(false) } else { sharing = true }
                        }
                    }
                    Button("Remove", role: .destructive) { removing = true }
                }
            }
            .padding(.horizontal, 14)
            Hair()
            BlockRow(name: "I saw", value: writeUp.body, style: .over)
            if !writeUp.lesson.isEmpty {
                Hair()
                BlockRow(name: "It taught me", value: writeUp.lesson, style: .over)
            }
            if !writeUp.next.isEmpty {
                Hair()
                Button {
                    pit.playbook.mark(writeUp.id, done: !writeUp.done)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(writeUp.done ? "I did it" : "Next time I’ll").font(.pitLabel(13)).foregroundStyle(
                                Color.soft
                            )
                            Text(writeUp.next).font(.pitButton(19)).tracking(-0.2)
                        }
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(
                            writeUp.done ? Color.onInk : .clear
                        )
                        .frame(width: 28, height: 28).background(writeUp.done ? Color.on : .clear)
                        .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Next time I’ll \(writeUp.next)")
                .accessibilityValue(writeUp.done ? "done" : "not done yet")
                .accessibilityAddTraits(writeUp.done ? [.isButton, .isSelected] : .isButton)
            }
        }
        .confirmationDialog("Remove this write-up?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) { pit.playbook.remove(writeUp: writeUp.id) }
        } message: {
            Text("The tests stay.")
        }
        .confirmationDialog("Share this write-up?", isPresented: $sharing, titleVisibility: .visible) {
            Button("Share it") { share(true) }
        } message: {
            Text("Anyone on \(Bundle.main.appName) can read it. The tests themselves stay private.")
        }
    }

    private func share(_ isShared: Bool) { pit.playbook.share(writeUp.id, isShared) }
}

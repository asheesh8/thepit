import SwiftUI

/// The pages about strategies and testing. They open from Log.
enum PlaybookPage: Equatable {
    case list, write
    case strategy(UUID), line(UUID, Strategy.Line), rename(UUID), lines(UUID), picture(UUID)
    /// Its real trades, and what its tests showed.
    case trades(UUID), taught(UUID)
    case testing(UUID), test(UUID)
    case writeUp(UUID)
    /// Which strategy a trade belongs to.
    case link(UUID)
    case others, other(UUID)
}

struct PlaybookView: View {
    let page: PlaybookPage

    var body: some View {
        switch page {
        case .list: StrategyListPage()
        case .trades(let id): TradesOfIt(id: id)
        case .taught(let id): TaughtPage(id: id)
        case .write: WriteStrategy()
        case .strategy(let id): StrategyPage(id: id)
        case .line(let id, let line): EditWords(id: id, line: line)
        case .rename(let id): EditWords(id: id, line: nil)
        case .lines(let id): MoreLines(id: id)
        case .picture(let id): PicturePage(id: id)
        case .testing(let id): TestingPage(id: id)
        case .test(let id): TestPage(id: id)
        case .writeUp(let id): WriteUpPage(id: id)
        case .link(let id): LinkPage(id: id)
        case .others: OthersPage()
        case .other(let id): OtherPage(id: id)
        }
    }
}

extension Pit {
    func open(_ page: PlaybookPage) { self.page = .playbook(page) }
}

// MARK: Words

extension Strategy.Line {
    /// How the line starts when it is read.
    var start: String {
        switch self {
        case .setup: "I wait for"
        case .entry: "I get in when"
        case .stop: "My stop goes"
        case .target: "I take profit at"
        case .risk: "I risk"
        case .mistakes: "I ruin it by"
        case .avoid: "I leave it alone when"
        case .market: "I trade it on"
        case .timeframes: "I read it on"
        case .notes: "I also know"
        case .mantra: "I tell myself"
        }
    }

    var question: String {
        switch self {
        case .setup: "What has to be there first?"
        case .entry: "What exactly gets me in?"
        case .stop: "Where am I wrong?"
        case .target: "Where do I get paid?"
        case .risk: "How much, and how many tries?"
        case .mistakes: "How do I usually spoil this one?"
        case .avoid: "When is it not worth taking?"
        case .market: "Which markets?"
        case .timeframes: "Which charts do I look at?"
        case .notes: "Anything else worth keeping?"
        case .mantra: "One line for when it gets hard."
        }
    }

    /// Ready words, so a line can be written with a thumb. They can be changed after.
    var ideas: [String] {
        switch self {
        case .setup: ["a sweep of Asia high", "a fair value gap that fails", "a 4-hour gap", "an opening range break", "a sweep of London low"]
        case .entry: ["the 5-minute closes back inside", "price comes back to the gap", "the 5-minute breaks structure"]
        case .stop: ["past the sweep", "behind the gap", "behind the last swing"]
        case .target: ["the other side of the range", "twice my risk", "the next session high or low"]
        case .risk: ["$100 a trade", "one micro", "$100, two tries a day"]
        case .mistakes: ["getting in before the sweep", "moving my stop", "chasing it"]
        case .avoid: ["there’s big news coming", "I missed the first move", "I already lost twice"]
        case .market: ["MNQ", "MES", "MGC", "NQ", "ES"]
        case .timeframes: ["the 4-hour, then the 5-minute", "the 15-minute, then the 1-minute"]
        case .notes: []
        case .mantra: ["no sweep, no trade", "the next one owes me nothing"]
        }
    }
}

extension Strategy {
    /// One written line as it reads on a page: thin start, bold words. Text that is its own sentence, as most on the
    /// website is, gets a colon in front.
    func reading(_ line: Line) -> [[Phrase]] {
        let parts = (words[line] ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = parts.first else { return [] }
        let own = parts.count > 1 || first.prefix(1) != first.prefix(1).lowercased() && first.dropFirst().first?.isLowercase == true
        return [[.app(line.start + (own ? ":" : "")), .mine(first.ended)]] + parts.dropFirst().map { [.mine($0.ended)] }
    }
}

struct StrategyLine: View {
    let strategy: Strategy
    let line: Strategy.Line
    var size: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(strategy.reading(line).enumerated()), id: \.offset) { Words($0.element, size: size) }
        }
    }
}

/// Room to type more than one line, with ready words underneath.
struct Typing: View {
    let label: String
    @Binding var text: String
    var ideas: [String] = []
    @FocusState private var focused: Bool
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("", text: $text, prompt: Text(label).foregroundStyle(Color.panelInk.opacity(0.8)), axis: .vertical)
                .font(.pitBold(26))
                .lineLimit(1...4)
                .tint(Color.panelMark)
                .focused($focused)
                .frame(minHeight: 48)
                .accessibilityLabel(label)
                .accessibilityIdentifier("typing")
            Rectangle().frame(height: 2).accessibilityHidden(true)
            if !ideas.isEmpty, text.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(ideas, id: \.self) { idea in
                            Button { text = idea } label: {
                                Text(idea).font(.pitLabel(17)).lineLimit(1).padding(.horizontal, 12).frame(minHeight: 44)
                                    .overlay { Rectangle().strokeBorder(Color.panelInk, lineWidth: 1.5) }.contentShape(Rectangle())
                            }
                            .buttonStyle(Pressed())
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -24)
                .padding(.top, 10)
            }
        }
        // The words land first, then the keyboard comes.
        .task {
            try? await Task.sleep(for: .seconds(motion?.moving == true ? 0.6 * Motion.pace : 0.05))
            focused = true
        }
    }
}

// MARK: The list

/// Opened from Log until Strategies is a name beside Trades and Days. Then only `StrategyList` and `WriteAStrategy` are needed.
private struct StrategyListPage: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        Screen {
            BackBar(to: "Log", back: { pit.show(.log) }) {}
            PlaybookTitle(name: "Strategies")
        } content: { StrategyList() } panel: { WriteAStrategy() }
    }
}

struct WriteAStrategy: View {
    @Environment(Pit.self) private var pit
    var body: some View { BottomAction(label: "Write a strategy") { pit.open(.write) }; Rule(faint: true) }
}

/// Every strategy with its counts, the last one used first. It has no top or bottom of its own.
struct StrategyList: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let strategies = pit.playbook.picks(pit.store.signed).compactMap { pit.playbook.strategy($0.id) }
        PlaybookGround {
            PlaybookTrouble()
            if strategies.isEmpty {
                PlaybookWords(title: "No strategies yet", text: "Write down what you wait for, where you get in and where you’re wrong. Then it’s there to pick when you check in.")
            }
            ForEach(strategies) { block($0) }
            if pit.sync.isOn { Block { BlockRow(name: "See what others trade") { pit.open(.others) } } }
        }
    }

    private func block(_ strategy: Strategy) -> some View {
        let trades = Score(pit.ledger.book.trades.filter { $0.strategy == strategy.id }), tests = pit.playbook.tests(of: strategy.id).count
        let counts = trades.all + tests == 0 ? "not traded or tested yet" : [trades.all > 0 ? trades.all.of("trade") : nil, tests > 0 ? tests.of("test") : nil].compactMap { $0 }.joined(separator: ", ")
        return Button { pit.open(.strategy(strategy.id)) } label: {
            Block {
                HStack(spacing: 10) {
                    Text(strategy.name).font(.pitButton(20)).tracking(-0.3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                }
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 52)
                Hair()
                FactsRow(Fact.counts(trades, tests: tests))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(strategy.name), \(counts)")
        .accessibilityAddTraits(.isButton)
    }
}

private extension Fact {
    static func counts(_ trades: Score, tests: Int) -> [Fact] {
        let traded = trades.all > 0
        return [Fact(name: "Real trades", value: traded ? "\(trades.all)" : "Not yet"),
                Fact(name: "Made money", value: traded ? trades.won.of("time") : "–"),
                Fact(name: "Tests", value: tests > 0 ? "\(tests)" : "Not yet")]
    }
}

/// The phone couldn't write the last change down.
private struct PlaybookTrouble: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        if pit.playbook.saveFailed {
            Button { pit.playbook.save() } label: {
                Text("This iPhone is full or locked, so the last thing you wrote isn’t saved. Tap to try again.")
                    .font(.pitLabel(16)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 12).contentShape(Rectangle())
            }
            .foregroundStyle(Color.panelInk).background(Color.panel)
        }
    }
}

// MARK: Writing

/// A name, then six short lines. Every line can be skipped.
private struct WriteStrategy: View {
    @Environment(Pit.self) private var pit
    @State private var strategy = Strategy()
    @State private var step = 0
    @State private var text = ""

    private var line: Strategy.Line? { step == 0 ? nil : Strategy.Line.asked[step - 1] }
    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var phrases: [Phrase] {
        guard let line else { return [.app("I call it"), .blank] }
        // The line before stays, so it is clear where this one goes.
        let last = Strategy.Line.asked.prefix(step - 1).last { strategy.words[$0] != nil }
        return [.mine(strategy.name.ended)] + (last.map { [.app($0.start), .mine(strategy.words[$0]!.ended)] } ?? []) + [.app(line.start), .blank]
    }

    var body: some View {
        Asking(left: "New strategy", back: step == 0 ? nil : back, cancel: { pit.open(.list) }, phrases: phrases, largest: step == 0 ? 84 : 50) {
            Tray(question: line?.question ?? "A name I’ll know in the morning.") {
                Typing(label: line == nil ? "Name" : "In my words", text: $text, ideas: line?.ideas ?? [])
                    .id(step)
                HStack(spacing: 20) {
                    Main(label: step == Strategy.Line.asked.count ? "That’s it" : "Next", carries: false, action: next).disabled(typed.isEmpty)
                    if line != nil { Plain(label: "Skip") { text = ""; next() } }
                }
                .padding(.vertical, 12)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func next() {
        if let line { strategy.write(typed, line) } else { strategy.name = typed }
        if step == Strategy.Line.asked.count {
            strategy.at = Clock.now
            pit.playbook.put(strategy)
            pit.open(.strategy(strategy.id))
        } else {
            go(step + 1)
        }
    }

    private func back() {
        if let line { strategy.write(typed, line) }
        go(step - 1)
    }

    private func go(_ next: Int) {
        pit.motion.move()
        step = next
        text = next == 0 ? strategy.name : strategy.words[Strategy.Line.asked[next - 1]] ?? ""
    }
}

/// One line of a strategy, or its name.
private struct EditWords: View {
    let id: UUID
    let line: Strategy.Line?
    @Environment(Pit.self) private var pit
    @State private var text: String?

    private var typed: String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let strategy = pit.playbook.strategy(id)
        Asking(left: strategy?.name ?? "", cancel: { pit.open(.strategy(id)) }, phrases: [.app(line?.start ?? "I call it"), .blank], largest: 76) {
            Tray(question: line?.question ?? "Days I already signed keep the old name.") {
                Typing(label: line == nil ? "Name" : "In my words", text: Binding { text ?? "" } set: { text = $0 }, ideas: line?.ideas ?? [])
                Main(label: typed.isEmpty && line != nil ? "Take the line out" : "Keep it", carries: false) {
                    pit.playbook.edit(id) { if let line { $0.write(typed, line) } else { $0.name = typed } }
                    pit.open(.strategy(id))
                }
                .disabled(typed.isEmpty && (line == nil || strategy?.words[line!] == nil))
                .padding(.vertical, 12)
            }
        }
        .onAppear { if text == nil { text = (line.map { strategy?.words[$0] } ?? strategy?.name) ?? "" } }
    }
}

/// The lines nobody has written yet.
private struct MoreLines: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        let strategy = pit.playbook.strategy(id)
        Asking(left: strategy?.name ?? "", cancel: { pit.open(.strategy(id)) }, phrases: [.mine((strategy?.name ?? "").ended), .blank], largest: 76) {
            Tray(question: "Which line do I want to add?") {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Strategy.Line.allCases.filter { strategy?.words[$0] == nil }, id: \.self) { line in
                            Answer(label: line.start, size: 30, height: 52) { pit.open(.line(id, line)) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 420).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: One strategy

private struct StrategyPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var removing = false
    @State private var sharing = false

    var body: some View {
        if let strategy = pit.playbook.strategy(id) {
            let trades = pit.ledger.book.trades.filter { $0.strategy == id }, tests = pit.playbook.tests(of: id)
            let real = Score(trades), tested = Score(tests), taught = pit.playbook.writeUps(of: id).count
            Screen {
                BackBar(to: "Strategies", back: { pit.open(.list) }) {
                    MoreMenu {
                        Button("Make a picture") { pit.open(.picture(id)) }
                        Button("Rename") { pit.open(.rename(id)) }
                        Button("Remove", role: .destructive) { removing = true }
                    }
                }
                PlaybookTitle(name: strategy.name, note: strategy.shared ? "Shared with other traders" : "Only I see this")
            } content: {
                PlaybookGround {
                    PlaybookTrouble()
                    Block {
                        FactsRow(Fact.counts(real, tests: tested.all) + [Fact(name: "Tests net", value: tested.all == 0 ? "–" : tested.sum)])
                    }
                    if 1..<Score.enough ~= max(real.all, tested.all) { PlaybookNote(text: "Under \(Score.enough), luck does most of the talking.") }
                    Block {
                        ForEach(strategy.written, id: \.self) { line in
                            BlockRow(name: line.start, value: strategy.words[line] ?? "", style: .over) { pit.open(.line(id, line)) }
                            if line != strategy.written.last || strategy.written.count < Strategy.Line.allCases.count { Hair() }
                        }
                        if strategy.written.count < Strategy.Line.allCases.count { BlockRow(name: "Add a line") { pit.open(.lines(id)) } }
                    }
                    if real.all + taught > 0 {
                        Block {
                            if real.all > 0 { BlockRow(name: "My trades of it", value: "\(real.all)") { pit.open(.trades(id)) } }
                            if real.all > 0, taught > 0 { Hair() }
                            if taught > 0 { BlockRow(name: "What the tests taught me", value: "\(taught)") { pit.open(.taught(id)) } }
                        }
                    }
                }
            } panel: {
                HStack(spacing: 10) {
                    PanelButton(label: "Test it") { pit.open(.testing(id)) }
                    if pit.sync.isOn || strategy.shared {
                        PanelButton(label: strategy.shared ? "Stop sharing" : "Share it", filled: false) {
                            if strategy.shared { pit.playbook.edit(id) { $0.shared = false } } else { sharing = true }
                        }
                    }
                }
                .padding(.bottom, 4)
            }
            .confirmationDialog("Remove \(strategy.name)?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove it", role: .destructive) { pit.playbook.remove(strategy: id); pit.open(.list) }
            } message: { Text("Its tests and write-ups go too. Real trades stay in my log.") }
            .confirmationDialog("Share \(strategy.name)?", isPresented: $sharing, titleVisibility: .visible) {
                Button("Share these lines") { pit.playbook.edit(id) { $0.shared = true } }
            } message: { Text("Anyone on \(Bundle.main.appName) can read these lines and copy them. My trades, tests and counts stay private.") }
        } else {
            Color.paper.onAppear { pit.open(.list) }
        }
    }
}

/// Every real trade of one strategy, newest first.
private struct TradesOfIt: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        let trades = Array(pit.ledger.book.trades.filter { $0.strategy == id }.sorted { $0.at > $1.at })
        Screen {
            BackBar(to: pit.playbook.strategy(id)?.name ?? "Strategy", back: { pit.open(.strategy(id)) }) {}
            PlaybookTitle(name: "My trades of it")
        } content: {
            PlaybookGround {
                if trades.isEmpty { PlaybookWords(title: "None yet", text: "A trade in the plan lands here by itself on days I wait for this one.") } else { Block {
                    LazyVStack(spacing: 0) {
                        ForEach(trades) { trade in
                            BlockRow(name: trade.result.signedDollars, value: "\(trade.side.rawValue.capitalized) \(trade.market), \(trade.day.short)") { pit.page = .trade(trade.id) }
                                .modifier(Marked(on: !trade.inPlan))
                            if trade.id != trades.last?.id { Hair() }
                        }
                    }
                } }
            }
        } panel: {}
    }
}

// MARK: In the check-in and the log

/// "What setup are you waiting for?" With strategies of their own, a trader sees those first and the rest one tap away.
struct SetupTray: View {
    let strategies: [CheckIn.Own]
    let previous: CheckIn?
    /// "Yesterday's is first.", when something from last time is.
    let note: (Bool) -> String
    let own: (CheckIn.Own) -> Void
    let setup: (CheckIn.Setup) -> Void
    @State private var more = false
    @Environment(Motion.self) private var motion: Motion?

    private enum Option: Hashable { case own(CheckIn.Own), setup(CheckIn.Setup) }

    private var last: Option? {
        guard let setup = previous?.setup else { return nil }
        guard setup == .own else { return .setup(setup) }
        return strategies.first { $0.id == previous?.own?.id }.map(Option.own)
    }

    private var all: [Option] { strategies.map(Option.own) + CheckIn.Setup.builtIn.map(Option.setup) }

    /// Seven lines fit the smallest iPhone, and sitting out has to be one of them.
    private var first: [Option] {
        let order = strategies.isEmpty ? (all + [.setup(.none)]).starting(with: last) : all.starting(with: last)
        if strategies.isEmpty { return order }
        return strategies.count == 1 ? order + [.setup(.none)] : Array(order.prefix(3))
    }

    var body: some View {
        Tray(question: more ? "What setup are you waiting for?" : "What setup are you waiting for?" + note(last != nil)) {
            if more {
                ScrollView {
                    VStack(spacing: 0) { ForEach(all.filter { !first.contains($0) }, id: \.self) { answer($0) } }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                Rule(faint: true)
                Plain(label: "Back to mine") { turn(false) }
            } else {
                ForEach(first, id: \.self) { answer($0) }
                if strategies.count > 1 {
                    Answer(label: "another setup", size: 28, height: 46) { turn(true) }
                    answer(.setup(.none))
                }
            }
        }
    }

    private func turn(_ on: Bool) { motion?.move(); more = on }

    private func answer(_ option: Option) -> some View {
        switch option {
        case .own(let value): Answer(label: value.name, size: 28, height: 46) { own(value) }
        case .setup(let value): Answer(label: value.label, size: 28, height: 46) { setup(value) }
        }
    }
}

/// On a trade's page: which strategy it was, and a way to change that.
struct StrategyOfTrade: View {
    let trade: Trade
    @Environment(Pit.self) private var pit

    var body: some View {
        let strategy = pit.playbook.strategy(trade.strategy)
        if !pit.playbook.book.strategies.isEmpty {
            Button { pit.open(.link(trade.id)) } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(strategy.map { "Setup: \($0.name)" } ?? "Not one of my strategies").multilineTextAlignment(.leading)
                    Spacer()
                    Text("Change").underline()
                }
                .font(.pitLabel(16)).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
        }
    }
}

private struct LinkPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        Asking(left: "", cancel: { pit.page = .trade(id) }, phrases: [.app("This trade was"), .blank], largest: 84) {
            Tray(question: "Which of my strategies was it?") {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(pit.playbook.picks(pit.store.signed), id: \.self) { own in
                            Answer(label: own.name, size: 32, height: 58) { link(own.id) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                Answer(label: "none of them", size: 32, height: 58) { link(nil) }
            }
        }
    }

    private func link(_ strategy: UUID?) {
        pit.ledger.change { book in
            if let i = book.trades.firstIndex(where: { $0.id == id }) { book.trades[i].strategy = strategy }
        }
        pit.page = .trade(id)
    }
}

import SwiftUI

/// Scrolling back through old charts: one tap for each trade, kept apart from real ones.
struct TestingPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    private enum Step { case board, market, otherMarket, risk, amount }
    @State private var step: Step?
    @State private var market = ""
    @State private var digits = ""

    private var desk: Playbook.Desk? { pit.playbook.book.desks?[id] }
    private var strategy: Strategy? { pit.playbook.strategy(id) }

    var body: some View {
        let name = strategy?.name ?? ""
        switch step ?? (desk == nil ? .market : .board) {
        case .board: board(name)
        case .market, .otherMarket:
            Asking(left: name, cancel: leave, phrases: [.app("I’m testing"), .mine(name), .app("on"), .blank], largest: 64) {
                if step == .otherMarket {
                    Tray(question: "Which market?") {
                        Line(label: "Symbol", text: $market, limit: 8, done: useMarket).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        Main(label: "Next", action: useMarket).disabled(market.trimmingCharacters(in: .whitespaces).isEmpty).padding(.vertical, 12)
                    }
                } else {
                    Tray(question: "On which chart?") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                            ForEach(Trade.markets, id: \.self) { name in Answer(label: name, size: 40, height: 62) { market = name; go(.risk) } }
                            Answer(label: "Other", size: 40, height: 62) { market = ""; go(.otherMarket) }
                        }
                    }
                }
            }
        case .risk:
            Asking(left: name, back: { go(.market) }, cancel: leave,
                   phrases: [.app("On"), .mine(market), .app("I risk"), number.map { .mine($0.dollars) } ?? .blank, .app("a trade.")], largest: 76) {
                Tray(question: "That’s 1R. A trade that makes twice as much is 2R.") {
                    Keypad(digits: $digits)
                    Main(label: number.map { "Risk \($0.dollars)" } ?? "How much?") {
                        pit.playbook.set(desk: .init(market: market, side: desk?.side ?? .long, risk: number!), for: id)
                        digits = ""; go(.board)
                    }
                    .disabled(number == nil).padding(.vertical, 8)
                }
            }
        case .amount:
            Asking(left: name, back: { digits = ""; go(.board) }, cancel: leave, phrases: [.app("It moved"), number.map { .mine($0.dollars) } ?? .blank], largest: 84) {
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
    private func leave() { if desk == nil || step == nil || step == .board { pit.open(.strategy(id)) } else { digits = ""; go(.board) } }
    private func useMarket() {
        market = market.trimmingCharacters(in: .whitespaces).uppercased()
        if !market.isEmpty { go(.risk) }
    }
    private func other(_ sign: Double) { pit.playbook.log(dollars: sign * Double(number!), for: id); digits = ""; go(.board) }

    // MARK: The board

    private func board(_ name: String) -> some View {
        let tests = pit.playbook.tests(of: id), tally = Score(tests)
        return GeometryReader { screen in
            VStack(spacing: 0) {
                TopBar(left: "Testing \(name)") { Button("Done") { pit.open(.strategy(id)) }.buttonStyle(Reach(.trailing)) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if tests.isEmpty {
                            Words([.app("I scroll back, find"), .mine("the setup,"), .app("and tap what it did.")], size: 54)
                            Words([.app("The losers count too.")], size: 25)
                        } else {
                            Words([.mine("\(tally.all.of("test"))."), .app("I won"), .mine("\(tally.won)."), .app("I’m"), .mine("\(tally.net).")], size: 62)
                            if tally.all < Score.enough { Words([.app("Under \(Score.enough), luck does most of the talking.")], size: 25) }
                            results(tests)
                        }
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 16)
                    // A tap changes the count and adds a row, so both fade instead of snapping.
                    .animation(.easeOut(duration: 0.25), value: tests.count)
                }
                .scrollBounceBehavior(.basedOnSize)
                .modifier(Arrives(part: .page))
                if let desk { buttons(desk, tests) }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
        .sensoryFeedback(.selection, trigger: tests.count)
    }

    /// Newest first. Winners are bold.
    private func results(_ tests: [TestTrade]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 0) {
            ForEach(tests.prefix(60)) { test in
                let won = (test.result ?? 0) > 0
                Button { pit.open(.test(test.id)) } label: {
                    Text(test.short).font(.custom(won ? PitFont.bold : PitFont.regular, fixedSize: 24)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
                        .overlay(alignment: .bottom) { if !test.note.isEmpty { Rectangle().frame(height: 2) } }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityLabel("Test, \(test.short), \(test.side.rawValue) \(test.market)")
            }
        }
    }

    private func buttons(_ desk: Playbook.Desk, _ tests: [TestTrade]) -> some View {
        Tray {
            HStack(spacing: 0) {
                ForEach(Trade.Side.allCases, id: \.self) { side in
                    Button { var new = desk; new.side = side; pit.playbook.set(desk: new, for: id) } label: {
                        Text(side.rawValue).font(.pitBold(34)).tracking(-0.9)
                            .overlay(alignment: .bottom) { if desk.side == side { Rectangle().frame(height: 4).offset(y: -1) } }
                            .opacity(desk.side == side ? 1 : 0.8)
                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed())
                    .accessibilityAddTraits(desk.side == side ? .isSelected : [])
                }
            }
            Rule(faint: true).padding(.vertical, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                result("lost 1R", -1); result("even", 0); result("made 1R", 1)
                result("made 2R", 2); result("made 3R", 3)
                Answer(label: "other", size: 29, height: 62) { digits = ""; go(.amount) }
            }
            Rule(faint: true).padding(.top, 4)
            Button { market = desk.market; digits = ""; go(.market) } label: {
                HStack { Text("\(desk.market), 1R is \(desk.risk.dollars)").lineLimit(1); Spacer(); Text("Change") }
                    .font(.pitBold(17)).frame(minHeight: 46).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            Rule(faint: true)
            HStack {
                Plain(label: "Undo") { if let last = tests.first { pit.playbook.remove(test: last.id) } }.disabled(tests.isEmpty).opacity(tests.isEmpty ? 0.5 : 1)
                Spacer()
                Plain(label: "Write it up") { pit.open(.writeUp(id)) }.disabled(tests.isEmpty).opacity(tests.isEmpty ? 0.5 : 1)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    private func result(_ label: String, _ multiple: Double) -> some View {
        Answer(label: label, size: 29, height: 62) { pit.playbook.log(multiple, for: id) }
    }
}

extension TestTrade {
    /// "+2R", "−1R", "0R", or dollars when nobody said what was risked.
    var short: String {
        guard let multiple else { return result.map { Int($0.rounded()).signedDollars } ?? "no result" }
        return (multiple > 0 ? "+" : multiple < 0 ? "−" : "") + abs(multiple).inR
    }

    var sentence: [Phrase] {
        let what: String = switch result ?? 0 {
        case let r where r > 0: "made \(multiple.map { abs($0).inR + ", " } ?? "")\(Int(abs(r).rounded()).dollars)."
        case let r where r < 0: "lost \(multiple.map { abs($0).inR + ", " } ?? "")\(Int(abs(r).rounded()).dollars)."
        default: result == nil ? "no result written." : "broke even."
        }
        return [.app("On an old chart I was"), .mine("\(side.rawValue) \(market)."), .app("It"), .mine(what)]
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
                TopBar(left: "A test, not a real trade") { Button("Done") { leave(test) }.buttonStyle(Reach(.trailing)) }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Words(test.sentence, size: 50)
                        if !test.note.isEmpty, note == nil { Rule(); Words([.app(test.note)], size: 26) }
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                }
            } panel: {
                if note != nil {
                    Typing(label: "What did it teach me?", text: Binding { note ?? "" } set: { note = $0 })
                    Main(label: "Keep the note", carries: false) {
                        pit.playbook.edit(test: id) { $0.note = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
                        note = nil
                    }
                    .padding(.vertical, 12)
                } else {
                    HStack {
                        Plain(label: test.note.isEmpty ? "Add a note" : "Change the note") { note = test.note }
                        Spacer()
                        Plain(label: "Remove") { leave(test); pit.playbook.remove(test: id) }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                Rule(faint: true)
            }
        } else {
            Color.paper.onAppear { pit.open(.list) }
        }
    }

    private func leave(_ test: TestTrade) { pit.open(test.strategy.map { .testing($0) } ?? .list) }
}

// MARK: Write-ups

/// What a run of tests showed: one thing seen, one thing learned, one thing to carry on with.
struct WriteUpPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var step = 0
    @State private var texts = ["", "", ""]

    private let starts = ["I saw", "It taught me", "Next time I’ll"]
    private let questions = ["What kept showing up?", "What do I know now that I didn’t?", "One thing to carry into the next run."]
    private let ideas = [["it works best after a sweep", "most losers came late in the session", "I’d have skipped half of these"],
                         ["wait for the close", "the first try is the good one", "it needs room to the next level"],
                         ["only take it in the first hour", "test 20 more before I trade it", "write down the ones I skip"]]

    private var typed: String { texts[step].trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let count = pit.playbook.fresh(id).count
        let before = (0..<step).flatMap { i -> [Phrase] in texts[i].isEmpty ? [] : [.app(starts[i]), .mine(texts[i].ended)] }
        Asking(left: pit.playbook.strategy(id)?.name ?? "", back: step == 0 ? nil : { pit.motion.move(); step -= 1 }, cancel: { pit.open(.testing(id)) },
               phrases: [.app("In"), .mine(count.of("test"))] + before + [.app(starts[step]), .blank], largest: step == 0 ? 76 : 46) {
            Tray(question: questions[step]) {
                Typing(label: "In my words", text: $texts[step], ideas: ideas[step]).id(step)
                HStack(spacing: 20) {
                    Main(label: step == 2 ? "That’s it" : "Next", carries: false) { texts[step] = typed; next(count) }.disabled(typed.isEmpty)
                    if step > 0 { Plain(label: "Skip") { texts[step] = ""; next(count) } }
                }
                .padding(.vertical, 12)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func next(_ count: Int) {
        if step < 2 { pit.motion.move(); step += 1; return }
        pit.playbook.put(WriteUp(strategy: id, title: "\(count.of("test")), \(pit.day.short)", body: texts[0], tests: count, lesson: texts[1], next: texts[2]))
        pit.open(.strategy(id))
    }
}

/// A write-up on its strategy's page. What they said they'd do next can be ticked off.
struct WriteUpRow: View {
    let writeUp: WriteUp
    @Environment(Pit.self) private var pit
    @State private var removing = false
    @State private var sharing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rule()
            HStack {
                Text(writeUp.title).lineLimit(2)
                Spacer()
                if writeUp.shared { Text("Shared") }
                Menu {
                    if pit.sync.isOn || writeUp.shared {
                        Button(writeUp.shared ? "Stop sharing" : "Share") { if writeUp.shared { share(false) } else { sharing = true } }
                    }
                    Button("Remove", role: .destructive) { removing = true }
                } label: { Text("Change").underline().frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle()) }
            }
            .font(.pitLabel(16))
            ForEach(Array(writeUp.body.split(whereSeparator: \.isNewline).enumerated()), id: \.offset) { i, part in
                Words((i == 0 ? [.app("I saw")] : []) + [.mine(String(part).ended)], size: 30)
            }
            if !writeUp.lesson.isEmpty { Words([.app("It taught me"), .mine(writeUp.lesson.ended)], size: 30) }
            if !writeUp.next.isEmpty {
                Button {
                    var new = writeUp; new.done.toggle(); pit.playbook.put(new)
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: writeUp.done ? "checkmark" : "square").font(.system(size: 24, weight: .bold)).frame(width: 30, height: 34)
                        Words([.app(writeUp.done ? "I did it:" : "Next time I’ll"), .mine(writeUp.next.ended)], size: 30)
                    }
                    .padding(.vertical, 10).padding(.leading, 24).padding(.trailing, 20)
                    .foregroundStyle(writeUp.done ? Color.ink : Color.panelInk)
                    .background(writeUp.done ? Color.paper : Color.panel)
                    .padding(.leading, -24).padding(.trailing, -20)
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
        } message: { Text("The tests stay.") }
        .confirmationDialog("Share this write-up?", isPresented: $sharing, titleVisibility: .visible) {
            Button("Share it") { share(true) }
        } message: { Text("Anyone on \(Bundle.main.appName) can read it. The tests themselves stay private.") }
    }

    private func share(_ on: Bool) { var new = writeUp; new.shared = on; pit.playbook.put(new) }
}

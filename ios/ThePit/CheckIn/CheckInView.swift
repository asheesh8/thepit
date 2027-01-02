import SwiftUI

struct CheckInView: View {
    let store: CheckInStore
    /// The line they left themselves at the last close, shown on the first page.
    let note: String?
    /// The trader's strategies, the last one used first.
    let strategies: [CheckIn.Own]
    let leave: () -> Void
    @State private var checkIn: CheckIn
    /// An earlier answer being changed.
    @State private var editing: CheckIn.Step?
    @State private var choosingEntry = false
    @Environment(\.scenePhase) private var phase
    @Environment(Motion.self) private var motion: Motion?

    init(store: CheckInStore, note: String? = nil, strategies: [CheckIn.Own] = [], leave: @escaping () -> Void) {
        self.store = store
        self.note = note
        self.strategies = strategies
        self.leave = leave
        _checkIn = State(initialValue: store.today())
    }

    private var step: CheckIn.Step? { editing ?? checkIn.nextStep }

    var body: some View {
        Group {
            if checkIn.signedAt != nil {
                SignedView(checkIn: checkIn, done: leave)
            } else if let step {
                question(step)
            } else {
                SignView(checkIn: checkIn, change: change, sign: sign)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.selection, trigger: checkIn)
        .onChange(of: phase) { _, now in
            // The app was left open past 6:00 PM New York time, so this is a new check-in.
            if now == .active, checkIn.day != TradingDay() {
                editing = nil
                choosingEntry = false
                checkIn = store.today()
            }
        }
    }

    private func question(_ step: CheckIn.Step) -> some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                TopBar(left: checkIn.day.name) { Button("Skip for now", action: leave).buttonStyle(Reach(.trailing)) }
                SentenceView(
                    phrases: phrases(step),
                    largest: largest(step) * min(1.12, max(1, screen.size.width / 402)),
                    ink: .ink,
                    scrolls: true,
                    moves: true,
                    change: change
                )
                .padding(.leading, 24)
                .padding(.trailing, 20)
                .padding(.top, screen.size.height > 740 ? 10 : 0)
                .padding(.bottom, 14)
                if step == .sleep, let note, !note.isEmpty {
                    Text("You left yourself a note: \(note)")
                        .font(.pitLabel(18))
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 20)
                }
                if step == .setup, !choosingEntry { MarketWarning(day: checkIn.day) }
                tray(step).environment(\.pitScale, min(1, max(0.7, screen.size.height / 780)))
                    .environment(\.pitWidth, screen.size.width - 48)
            }
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }

    private func phrases(_ step: CheckIn.Step) -> [Phrase] {
        checkIn.sentence(open: checkIn.needsReply(step) ? nil : step)
    }

    private func largest(_ step: CheckIn.Step) -> CGFloat {
        switch step {
        case .sleep: 124
        case .mood: 90
        case .push: checkIn.needsReply(step) ? 56 : 76
        case .argument: checkIn.needsReply(step) ? 45 : 62
        case .body: 50
        case .habit, .setup: 46
        default: 42
        }
    }

    // MARK: Answers

    @ViewBuilder
    private func tray(_ step: CheckIn.Step) -> some View {
        if choosingEntry {
            entryTray
        } else {
            switch step {
            case .sleep:
                Tray(question: "How much did you sleep?") {
                    ForEach(CheckIn.Sleep.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 44, height: 62) { answer { $0.sleep = option } }
                    }
                }
            case .mood:
                Tray(question: "What state are you in right now?") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 0) {
                        ForEach(CheckIn.Mood.allCases, id: \.self) { option in
                            Answer(label: option.rawValue, size: 48, height: 78) { answer { $0.mood = option } }
                        }
                    }
                }
            case .push where checkIn.needsReply(step):
                reply(
                    "The loss is already over. The next trade owes you nothing.",
                    button: "I’ll come back later",
                    action: { later { $0.push = nil } },
                    keepGoing: { $0.keptGoingAfterLoss = true }
                )
            case .push:
                Tray(question: "Is anything pushing you to trade today?") {
                    ForEach(CheckIn.Push.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 31, height: 58) {
                            answer(.push) { $0.answer(push: option) }
                        }
                    }
                }
            case .argument where checkIn.needsReply(step):
                reply(
                    "Make it right before you trade. The market will still be here.",
                    button: "I’ll do that first",
                    action: { later { $0.argument = nil } },
                    keepGoing: { $0.keptGoing = true }
                )
            case .argument: argument
            case .body where checkIn.needsReply(step):
                reply(
                    "Sit this one out. There will be another open.",
                    button: "I’ll sit out today",
                    action: { answer { $0.sitOut() } },
                    keepGoing: { $0.keptGoingAfterBody = true }
                )
            case .body:
                Tray(question: "Drinking, smoking or sick?") {
                    ForEach(CheckIn.Body.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 38, height: 62) { answer(.body) { $0.answer(body: option) } }
                    }
                }
            case .habit:
                if let habit = checkIn.habit {
                    Tray(question: habit.question) {
                        ForEach(Habit.Answer.allCases, id: \.self) { option in
                            Answer(label: habit.label(option), size: 38, height: 66) {
                                answer { $0.habitAnswer = option }
                            }
                        }
                    }
                }
            case .room:
                RoomTray(accounts: store.accounts) { account in answer { $0.answer(account: account) } }
            case .stop:
                StopTray(
                    room: checkIn.account?.room ?? 0,
                    start: checkIn.stop ?? previous?.stop,
                    note: note(previous?.stop != nil, "filled in")
                ) { stop in
                    answer { $0.stop = stop }
                }
            case .setup:
                SetupTray(strategies: strategies, previous: previous, note: { note($0, "first") }) { own in
                    answer { $0.answer(own: own) }
                } setup: { option in
                    answer { $0.answer(setup: option) }
                }
            case .level: level
            case .promise:
                Tray(question: "What will you do?" + note(previous?.promise != nil, "first")) {
                    ForEach(CheckIn.Promise.allCases.starting(with: previous?.promise), id: \.self) { option in
                        Answer(label: option.label, size: 28, height: 62) { answer { $0.promise = option } }
                    }
                }
            }
        }
    }

    private var argument: some View {
        Tray(question: "Have you argued with anyone?") {
            ForEach(CheckIn.Argument.allCases, id: \.self) { option in
                Answer(label: option.label, size: 33, height: 66) {
                    answer(.argument) { $0.answer(argument: option) }
                }
            }
        }
    }

    /// What the app says back. They can always keep going.
    private func reply(
        _ text: String,
        button: String,
        action: @escaping () -> Void,
        keepGoing: @escaping (inout CheckIn) -> Void
    ) -> some View {
        Tray {
            Reply(text: text).padding(.bottom, 22)
            Main(label: button, action: action)
            Plain(label: "Keep going anyway") { answer { keepGoing(&$0) } }.frame(maxWidth: .infinity)
        }
    }

    /// Leave, and ask the question again when they come back.
    private func later(_ undo: (inout CheckIn) -> Void) {
        undo(&checkIn)
        store.keep(checkIn)
        leave()
    }

    private var level: some View {
        Tray(question: "Which level?") {
            LazyVGrid(columns: [GridItem(.flexible(minimum: 180)), GridItem(.flexible())], spacing: 0) {
                ForEach(CheckIn.Level.allCases, id: \.self) { option in
                    Answer(label: option.label, size: 27, height: 56) { answer { $0.level = option } }
                }
            }
            Rectangle().frame(height: 1).opacity(0.45).padding(.top, 8).modifier(Arrives())
            Button {
                choosingEntry = true
            } label: {
                HStack {
                    Text("Entry off the \(checkIn.entryMinutes)-minute")
                    Spacer()
                    Text("Change")
                }
                .modifier(Arrives())
                .font(.pitButton(17)).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
        }
    }

    private var entryTray: some View {
        Tray(question: "Which chart do you enter off?") {
            ForEach([1, 3, 5, 15], id: \.self) { minutes in
                Answer(label: "\(minutes)-minute", size: 33, height: 58) {
                    checkIn.entryMinutes = minutes
                    choosingEntry = false
                    store.keep(checkIn)
                }
            }
        }
    }

    // MARK: Moving through

    private var previous: CheckIn? { store.previousPlan(to: checkIn.day) }

    private func note(_ show: Bool, _ what: String) -> String {
        guard show, let previous else { return "" }
        return previous.day.isDayBefore(checkIn.day) ? " Yesterday’s is \(what)." : " Last time’s is \(what)."
    }

    /// An answer the app replies to isn't kept until they have read the reply.
    private func answer(_ step: CheckIn.Step? = nil, _ set: (inout CheckIn) -> Void) {
        var next = checkIn
        set(&next)
        motion?.move()
        if let step, next.needsReply(step) {
            editing = step
            checkIn = next
            return
        }
        editing = nil
        checkIn = next
        store.keep(next)
    }

    private func change(_ step: CheckIn.Step) {
        choosingEntry = false
        motion?.move()
        // These can hold a reply that has to be read again.
        if step == .argument { checkIn.argument = nil }
        if step == .push { checkIn.push = nil }
        if step == .body { checkIn.body = nil }
        editing = step
    }

    private func sign() {
        motion?.stop()
        checkIn.signedAt = Clock.now
        store.sign(checkIn)
    }
}

private struct Reply: View {
    let text: String
    @Environment(\.pitScale) private var scale
    @Environment(\.pitWidth) private var width

    var body: some View {
        Statement(text: text, size: 50 * max(scale, 0.8), width: width).modifier(Arrives())
    }
}

extension Array where Element: Equatable {
    func starting(with first: Element?) -> [Element] {
        guard let first, contains(first) else { return self }
        return [first] + filter { $0 != first }
    }
}

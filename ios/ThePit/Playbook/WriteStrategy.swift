import SwiftUI

// MARK: Writing

/// A name, then six short lines. Every line can be skipped.
struct WriteStrategy: View {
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
        return [.mine(strategy.name.ended)] + (last.map { [.app($0.start), .mine(strategy.words[$0]!.ended)] } ?? [])
            + [.app(line.start), .blank]
    }

    var body: some View {
        Asking(
            left: "New strategy",
            back: step == 0 ? nil : back,
            cancel: { pit.show(.strategies) },
            phrases: phrases,
            largest: step == 0 ? 84 : 50
        ) {
            Tray(question: line?.question ?? "A name I’ll know in the morning.") {
                Typing(label: line == nil ? "Name" : "In my words", text: $text, ideas: line?.ideas ?? [])
                    .id(step)
                HStack(spacing: 20) {
                    Main(label: step == Strategy.Line.asked.count ? "That’s it" : "Next", carries: false, action: next)
                        .disabled(typed.isEmpty)
                    if line != nil {
                        Plain(label: "Skip") {
                            text = ""
                            next()
                        }
                    }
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
struct EditWords: View {
    let id: UUID
    let line: Strategy.Line?
    @Environment(Pit.self) private var pit
    @State private var text: String?

    private var typed: String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let strategy = pit.playbook.strategy(id)
        Asking(
            left: strategy?.name ?? "",
            cancel: goBack,
            phrases: [.app(line?.start ?? "I call it"), .blank],
            largest: 76
        ) {
            Tray(question: line?.question ?? "Days I already signed keep the old name.") {
                Typing(
                    label: line == nil ? "Name" : "In my words",
                    text: Binding {
                        text ?? ""
                    } set: {
                        text = $0
                    },
                    ideas: line?.ideas ?? []
                )
                Main(label: typed.isEmpty && line != nil ? "Take the line out" : "Keep it", carries: false) {
                    pit.playbook.edit(id) { if let line { $0.write(typed, line) } else { $0.name = typed } }
                    goBack()
                }
                .disabled(typed.isEmpty && (line == nil || strategy?.words[line!] == nil))
                .padding(.vertical, 12)
            }
        }
        .onAppear { if text == nil { text = (line.map { strategy?.words[$0] } ?? strategy?.name) ?? "" } }
    }

    /// To the page the line stands on.
    private func goBack() {
        if let line, !Strategy.Line.inTheMoment.contains(line) {
            pit.open(.rest(id))
        } else {
            pit.open(.strategy(id))
        }
    }
}

/// The lines nobody has written yet.
struct MoreLines: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        let strategy = pit.playbook.strategy(id)
        Asking(
            left: strategy?.name ?? "",
            cancel: { pit.open(.rest(id)) },
            phrases: [.mine((strategy?.name ?? "").ended), .blank],
            largest: 76
        ) {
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

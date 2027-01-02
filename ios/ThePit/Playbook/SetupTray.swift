import SwiftUI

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

    private enum Option: Hashable {
        case own(CheckIn.Own)
        case setup(CheckIn.Setup)
    }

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
        Tray(question: more ? "What setup are you waiting for?" : "What setup are you waiting for?" + note(last != nil))
        {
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

    private func turn(_ on: Bool) {
        motion?.move()
        more = on
    }

    private func answer(_ option: Option) -> some View {
        switch option {
        case .own(let value): Answer(label: value.name, size: 28, height: 46) { own(value) }
        case .setup(let value): Answer(label: value.label, size: 28, height: 46) { setup(value) }
        }
    }
}

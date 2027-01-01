import SwiftUI

/// Strategies other traders chose to share. Only for someone signed in.
struct OthersPage: View {
    @Environment(Pit.self) private var pit
    @State private var found: [Playbook.Shared]?
    @State private var failed = false

    var body: some View {
        Screen {
            TopBar(left: "Shared by other traders") { Button("Done") { pit.open(.list) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if failed {
                        Words([.mine("Couldn’t reach \(Bundle.main.appName)."), .app("My own strategies are still here.")], size: 50)
                    } else if let found, found.isEmpty {
                        Words([.app("Nobody has"), .mine("shared a strategy"), .app("yet.")], size: 66)
                    }
                    ForEach(found ?? []) { item in
                        Button { pit.open(.other(item.id)) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Rule()
                                Words([.mine(item.strategy.name)], size: 36).padding(.top, 8)
                                Text("by \(item.trader)").font(.pitLabel(17)).padding(.bottom, 14)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Pressed())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.strategy.name), by \(item.trader)")
                        .accessibilityAddTraits(.isButton)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
        } panel: {
            if failed { Plain(label: "Try again") { Task { await load() } }; Rule(faint: true) }
        }
        .task { await load() }
    }

    private func load() async {
        failed = false
        guard let trader = pit.sync.trader, let items = try? await Playbook.shared(trader) else { failed = true; return }
        found = items
    }
}

/// Someone else's strategy, to read and to copy. A profile can open this with the strategy's id.
struct OtherPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var item: Playbook.Shared?
    @State private var gone = false

    var body: some View {
        Screen {
            TopBar(left: item.map { "by \($0.trader)" } ?? "") { Button("Done") { pit.open(.others) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let item {
                        Words([.mine(item.strategy.name)], size: 62).accessibilityAddTraits(.isHeader)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(item.strategy.written, id: \.self) { line in
                                Rule()
                                StrategyLine(strategy: item.strategy, line: line).padding(.top, 10).padding(.bottom, 14)
                            }
                            Rule()
                        }
                        Text("This is another trader’s setup. Test it before trusting it.").font(.pitLabel(17))
                    } else if gone {
                        Words([.app("This one"), .mine("isn’t shared any more,"), .app("or there’s no connection.")], size: 50)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
        } panel: {
            if let item {
                Shout(label: "Copy it into mine", size: 44) { pit.open(.strategy(pit.playbook.copy(item.strategy).id)) }
                Rule(faint: true)
            }
        }
        .task {
            if let trader = pit.sync.trader, let found = try? await Playbook.shared(id, trader).first { item = found } else { gone = true }
        }
    }
}

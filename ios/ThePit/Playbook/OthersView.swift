import SwiftUI

/// Strategies other traders chose to share. Only for someone signed in.
struct OthersPage: View {
    @Environment(Pit.self) private var pit
    @State private var found: [Playbook.Shared]?
    @State private var failed = false

    var body: some View {
        Screen {
            BackBar(to: "Strategies", back: { pit.show(.strategies) }) {}
            PlaybookTitle(name: "Shared by others")
        } content: {
            PlaybookGround {
                if failed {
                    PlaybookWords(title: "I can’t reach \(Bundle.main.appName)", text: "Your own strategies are still here.")
                } else if let found, found.isEmpty {
                    PlaybookWords(title: "Nobody has shared one yet", text: "A strategy shows up here when a trader shares it.")
                }
                if let found, !found.isEmpty {
                    Block {
                        ForEach(found) { item in
                            BlockRow(name: item.strategy.name, value: "by \(item.trader)") { pit.open(.other(item.id)) }
                            if item.id != found.last?.id { Hair() }
                        }
                    }
                }
            }
        } panel: {
            if failed { PanelButton(label: "Try again") { Task { await load() } }.padding(.bottom, 4) }
        }
        .task { await load() }
    }

    private func load() async {
        failed = false
        guard pit.sync.isOn, let items = try? await Playbook.shared(nil, pit.sync.trader) else { failed = true; return }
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
            BackBar(to: "Shared by others", back: { pit.open(.others) }) {}
            if let item { PlaybookTitle(name: item.strategy.name, note: "by \(item.trader)") }
        } content: {
            PlaybookGround {
                if let item {
                    Block {
                        ForEach(item.strategy.written, id: \.self) { line in
                            BlockRow(name: line.start, value: item.strategy.words[line] ?? "", style: .over)
                            if line != item.strategy.written.last { Hair() }
                        }
                    }
                    PlaybookNote(text: "This is another trader’s setup. Test it before trusting it.")
                } else if gone {
                    PlaybookWords(title: "I can’t open this one", text: "It isn’t shared any more, or there’s no connection.")
                }
            }
        } panel: {
            if let item { PanelButton(label: "Copy it into mine") { pit.open(.strategy(pit.playbook.copy(item.strategy).id)) }.padding(.bottom, 4) }
        }
        .task {
            if pit.sync.isOn, let found = try? await Playbook.shared(id, pit.sync.trader).first { item = found } else { gone = true }
        }
    }
}

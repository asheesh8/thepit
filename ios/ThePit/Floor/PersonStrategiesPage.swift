import SwiftUI

/// The strategies one person shares. Each opens the page where it can be read and copied.
struct PersonStrategiesPage: View {
    let person: UUID
    let name: String
    @Environment(Pit.self) private var pit
    /// Nil until they arrive.
    @State private var strategies: [Playbook.Shared]?

    var body: some View {
        VStack(spacing: 0) {
            FloorBar(title: "\(name)’s strategies")
            ScrollView {
                VStack(spacing: 12) {
                    if let strategies {
                        if strategies.isEmpty {
                            BlockTitle(title: "Nothing shared any more")
                        } else {
                            list(strategies)
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task { await load() }
    }

    private func list(_ strategies: [Playbook.Shared]) -> some View {
        Block {
            ForEach(strategies) { shared in
                BlockRow(name: shared.strategy.name) { pit.open(.other(shared.id)) }
                if shared.id != strategies.last?.id { Hair() }
            }
        }
    }

    private func load() async {
        await pit.floor.attempt {
            strategies = try await Playbook.shared(by: person, pit.sync.trader)
        }
    }
}

// MARK: Getting back

/// Somebody's strategy opens from the list under Journal, and from their page on the Floor or in Chats.
/// It goes back to where it was opened.
extension Pit {
    private var cameFromPersonsPage: Bool { tab == .floor || tab == .chats }

    var othersStrategyWayBackName: String { cameFromPersonsPage ? "Strategies" : "Shared by others" }

    func leaveOthersStrategy() {
        if cameFromPersonsPage { page = .tabs } else { open(.others) }
    }

    /// Their list is empty for me from now on, so the way back skips it.
    func leaveBlockedTradersStrategy() {
        if case .strategies = floor.path.last?.page { floor.path.removeLast() }
        leaveOthersStrategy()
    }
}

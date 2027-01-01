import SwiftUI

/// Everyone this trader blocked. It opens from My account and data.
struct BlockedPage: View {
    @Environment(Pit.self) private var pit
    @State private var people: [FloorPerson]?
    /// What went wrong, in words.
    @State private var problem: String?

    var body: some View {
        Screen {
            BackBar(to: "My account and data") { pit.page = .accountAndData } trailing: { EmptyView() }
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    BlockTitle(title: "People I blocked")
                    if let problem {
                        Text(problem)
                            .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 26)
                    }
                    if let people { list(people) }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {}
        .task { await load() }
    }

    private func list(_ people: [FloorPerson]) -> some View {
        Block {
            if people.isEmpty {
                Text("I haven’t blocked anyone.")
                    .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                    .padding(14)
            }
            ForEach(people) { person in
                if person.id != people.first?.id { Hair() }
                row(person)
            }
        }
    }

    private func row(_ person: FloorPerson) -> some View {
        HStack(spacing: 12) {
            Photo(name: person.name, address: person.photo, size: 44)
            Text(person.name)
                .font(.pitButton(18)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            FillButton(label: "Unblock", on: false, paper: .card, size: 16) { unblock(person) }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 70)
    }

    private func load() async {
        await attempt { people = try await $0.people("", .blocked) }
    }

    private func unblock(_ person: FloorPerson) {
        Task {
            await attempt { home in
                try await home.block(person.id, on: false)
                withAnimation(.settle) { people?.removeAll { $0.id == person.id } }
            }
        }
    }

    /// The Floor's own notice shows only on the Floor, so this page says what went wrong itself.
    private func attempt(_ work: (FloorHome) async throws -> Void) async {
        guard let home = pit.floor.home else { return }
        do {
            try await work(home)
            problem = nil
        } catch is CancellationError {
            // The page closed first.
        } catch {
            problem = Floor.words(for: error)
        }
    }
}

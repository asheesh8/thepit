import SwiftUI

/// A name in a block, with what they said about themselves.
struct PersonRow<Side: View>: View {
    let person: FloorPerson
    let action: () -> Void
    @ViewBuilder var side: Side
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Photo(name: person.name, address: person.photo, size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(person.name).font(.pitButton(18)).lineLimit(1).minimumScaleFactor(0.6)
                        if !person.bio.isEmpty || person.followsMe {
                            Text(person.bio.isEmpty ? "Follows me" : person.bio).font(.pitLabel(15)).foregroundStyle(
                                Color.soft
                            ).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 70).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            side
        }
        .padding(.horizontal, 14)
    }
}

/// People in one block, with a thin line between them.
struct PeopleBlock<Side: View>: View {
    let people: [FloorPerson]
    @ViewBuilder let side: (FloorPerson) -> Side
    @Environment(Pit.self) private var pit
    var body: some View {
        Block {
            ForEach(people) { person in
                if person.id != people.first?.id { Hair() }
                PersonRow(person: person) {
                    pit.floor.open(.person(person.id))
                } side: {
                    side(person)
                }
            }
        }
    }
}

struct PeoplePage: View {
    @Environment(Pit.self) private var pit
    @State private var search = ""
    @State private var people: [FloorPerson]?
    /// Who is under which title. Following someone doesn't move them until the page is opened again.
    private struct Kin: Identifiable {
        let id: String
        let people: Set<UUID>
    }
    @State private var groups: [Kin] = []

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: pit.floor.under(pit.floor.path.last { $0.page == .people }), back: leave) {}.modifier(
                Settles(by: 0)
            )
            HStack(spacing: 12) {
                SymbolPicture(symbol: .find, grows: true)
                TextField("", text: $search, prompt: Text("Find someone by name").foregroundStyle(Color.soft))
                    .font(.custom(PitFont.regular, size: 19, relativeTo: .body)).tint(.mark).submitLabel(.search)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("Their name")
                    .onChange(of: search) { _, new in if new.count > 40 { search = String(new.prefix(40)) } }
            }
            .padding(.horizontal, 14).frame(minHeight: 52)
            .background(Color.card).overlay {
                Rectangle().strokeBorder(Color.ink, lineWidth: 1.5).allowsHitTesting(false)
            }
            .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 14)
            .modifier(Settles(by: 0))
            Hair().modifier(Settles(by: 0))
            ScrollView {
                VStack(spacing: 12) {
                    if let people {
                        if people.isEmpty {
                            Words(
                                search.trimmed.isEmpty
                                    ? [.mine("Nobody else"), .app("is here yet.")]
                                    : [.app("Nobody is called"), .mine(search.trimmed + ".")],
                                size: 30
                            ).padding(.leading, 24).padding(.trailing, 20)
                        }
                        ForEach(groups) { group in
                            BlockTitle(title: group.id)
                            PeopleBlock(people: people.filter { group.people.contains($0.id) }) { person in
                                FillButton(
                                    label: person.following ? "Following" : "Follow",
                                    on: person.following,
                                    paper: .card,
                                    size: 16
                                ) { pit.floor.follow(person, in: $people) }
                            }
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            .scrollDismissesKeyboard(.immediately)
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: [search, "\(pit.floor.path.last?.page == .people)"]) {
            // Waits for a pause in the typing.
            if people != nil { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled, pit.floor.path.last?.page == .people, let service = pit.floor.service else {
                return
            }
            await pit.floor.attempt {
                let found = try await service.people(search.trimmed, .all)
                withAnimation(.settle) {
                    people = found
                    groups = sorted(found)
                }
            }
        }
    }
    @Environment(\.leave) private var leave

    private func sorted(_ found: [FloorPerson]) -> [Kin] {
        guard search.trimmed.isEmpty else {
            return found.isEmpty ? [] : [Kin(id: "Found", people: Set(found.map(\.id)))]
        }
        let mine = Set(pit.floor.me?.markets ?? [])
        let new = found.filter { !$0.following }
        let alike = new.filter { !mine.isDisjoint(with: $0.markets) }
        let others = new.filter { mine.isDisjoint(with: $0.markets) }
        let all: [(String, [FloorPerson])] = [
            ("Trades what I trade", alike), (alike.isEmpty ? "People I don’t follow yet" : "Everyone else", others),
            ("People I follow", found.filter(\.following)),
        ]
        return all.filter { !$0.1.isEmpty }.map { Kin(id: $0.0, people: Set($0.1.map(\.id))) }
    }
}

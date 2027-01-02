import SwiftUI

/// A trader: how often they stuck to their plan, and what they shared. Profit isn't here.
struct PersonPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var person: FloorPerson?
    @State private var refs: [FloorItem.Ref]?
    @State private var gone = false
    @State private var asking = false
    @State private var working = false
    @State private var strategyCount = 0

    /// My own page, to look at the way others see it.
    private var mine: Bool { id == pit.floor.me?.id }

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            FloorBar(title: mine ? "How others see my page" : nil, more: person?.blocked == false && !mine) {
                if let person {
                    Button("Report") { floor.open(.report(Reported(.person, id, by: id, name: person.name))) }
                    Button("Block", role: .destructive) { asking = true }
                }
            }
            ScrollView {
                VStack(spacing: 12) {
                    if gone {
                        Words([.app("There’s"), .mine("nobody here"), .app("any more.")], size: 40).padding(
                            .leading,
                            24
                        ).padding(.trailing, 20)
                    }
                    if let person {
                        Block {
                            Face(name: person.name, photo: person.photo, about: about(person))
                            Hair()
                            if person.blocked {
                                blocked(person)
                            } else {
                                PlanLine(person: person)
                                if !mine {
                                    Hair()
                                    reaching(person)
                                }
                            }
                        }
                        if !person.blocked {
                            PersonDetailsBlock(person: person)
                            if strategyCount > 0 { strategiesRow(person) }
                        }
                        if person.blocked {
                            ForEach(floor.groups(with: id)) { group(in: $0) }
                        } else if let refs {
                            if !refs.isEmpty { BlockTitle(title: "Posts") }
                            OnePersonsPosts(refs: refs)
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: floor.path.last?.page) {
            if floor.path.last?.page == .person(id) || floor.path.last?.page == .seen { await load() }
        }
        // Without a connection the page already says so, and without these it only says less.
        .task { try? await floor.profileDetails.load(id) }
        .task { await countStrategies() }
        .confirmationDialog("Block \(person?.name ?? "")?", isPresented: $asking, titleVisibility: .visible) {
            if let person {
                Button("Block \(person.name)", role: .destructive) {
                    act {
                        try await $0.block(id, on: true)
                    } change: {
                        $0.blocked = true
                        $0.following = false
                        $0.followsMe = false
                        floor.drop(person: id)
                        pit.calls.shut(out: id)
                        Task { await floor.loadChats() }
                    }
                }
            }
        } message: {
            Text(
                "After a block, neither of you sees what the other writes. They aren’t told. You both stay in the groups you share until one of you leaves."
            )
        }
    }

    private func strategiesRow(_ person: FloorPerson) -> some View {
        Block {
            BlockRow(name: "Strategies", value: "\(strategyCount) shared") {
                pit.floor.open(.strategies(of: id, name: person.name))
            }
        }
    }

    /// Follow and Message, always both, so it is clear that one leads to the other.
    @ViewBuilder private func reaching(_ person: FloorPerson) -> some View {
        HStack(spacing: 0) {
            FillButton(
                label: person.following ? "Following" : person.followsMe ? "Follow back" : "Follow",
                on: !person.following,
                paper: .card,
                size: 17,
                height: 56,
                wide: true,
                selected: person.following,
                edge: false
            ) {
                let on = !person.following
                act {
                    try await $0.follow(id, on: on)
                } change: {
                    $0.following = on
                    $0.followers = ($0.followers ?? 0) + (on ? 1 : -1)
                }
            }
            Color.line.frame(width: 1, height: 48).accessibilityHidden(true)
            FillButton(
                label: "Message",
                symbol: .reply,
                on: person.canWrite,
                paper: .card,
                size: 17,
                height: 56,
                wide: true,
                selected: false,
                edge: false
            ) {
                // Dimmed, but a tap still says why.
                if person.canWrite { message() } else { pit.floor.problem = closed(person) }
            }
            .opacity(person.canWrite ? 1 : 0.45)
            .accessibilityHint(person.canWrite ? "" : closed(person))
        }
        .padding(1)
    }

    /// What they say about themselves, or else what they trade, and how many follow them.
    private func about(_ person: FloorPerson) -> String {
        let markets = person.markets.isEmpty ? "" : "Trades \(person.markets.formatted(.list(type: .and)))."
        let followers = (person.followers ?? 0).of("follower") + "."
        return [person.bio.isEmpty ? markets : person.bio, followers].filter { !$0.isEmpty }.joined(separator: " ")
    }

    @ViewBuilder private func blocked(_ person: FloorPerson) -> some View {
        Text("\(person.name) is blocked. We don’t see each other.").font(
            .custom(PitFont.regular, size: 18, relativeTo: .body)
        ).fixedSize(horizontal: false, vertical: true).padding(14)
        Hair()
        FillButton(
            label: "Unblock \(person.name)",
            on: false,
            paper: .card,
            size: 17,
            height: 56,
            wide: true,
            edge: false
        ) {
            act {
                try await $0.block(id, on: false)
            } change: {
                $0.blocked = false
            }
        }
        .disabled(working).padding(1)
    }

    /// A block doesn't end a group, and they could still be on a call in it.
    private func group(in chat: FloorChat) -> some View {
        Block {
            HStack(spacing: 12) {
                (Text("We’re both still in ") + Text(chat.name.ended).font(.pitButton(18))).font(
                    .custom(PitFont.regular, size: 18, relativeTo: .body)
                ).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                FillButton(label: chat.mine ? "Take them out" : "Leave it", on: false, paper: .card) {
                    Task { _ = await pit.floor.part(chat, from: id) }
                }
            }
            .padding(14)
        }
    }

    /// Why Message can't be used, and what would change that.
    private func closed(_ person: FloorPerson) -> String {
        if person.following { return "\(person.name) doesn’t follow me back yet. We can chat once they do." }
        return person.followsMe
            ? "\(person.name) follows me. Once I follow back, we can chat."
            : "We can chat once we both follow each other."
    }

    private func load() async {
        guard let service = pit.floor.service else { return }
        await pit.floor.attempt {
            async let items = service.feed(of: id, following: false, before: nil)
            let found = try await service.person(id), new = try await items
            pit.floor.keep(new)
            if let found { pit.floor.met(found) }
            withAnimation(.settle) {
                person = found
                gone = found == nil
                refs = new.map(\.ref)
            }
            if found?.blocked == true { await pit.floor.loadChats() }
        }
    }

    /// Without an answer the row isn't there, and the rest of the page still reads.
    private func countStrategies() async {
        guard pit.sync.isOn else { return }
        let shared = try? await Playbook.shared(by: id, pit.sync.trader)
        withAnimation(.settle) { strategyCount = shared?.count ?? 0 }
    }

    private func act(
        _ work: @escaping (FloorService) async throws -> Void,
        change: @escaping (inout FloorPerson) -> Void
    ) {
        guard let service = pit.floor.service, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await work(service) }), var new = person {
                change(&new)
                withAnimation(.settle) { person = new }
            }
            working = false
        }
    }

    private func message() {
        guard let service = pit.floor.service else { return }
        Task {
            await pit.floor.attempt {
                let chat = try await service.chat(with: id)
                await pit.floor.loadChats()
                pit.floor.open(.chat(chat))
            }
        }
    }
}

/// A face, a name, and one line about them. The top of everyone's page.
struct Face: View {
    let name: String
    let photo: String?
    let about: String
    /// Shows a chevron, for my own page, where it opens what I can change.
    var opens = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Photo(name: name, address: photo, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    // A long name goes on to a second line. With a scale factor, a name that was already there while
                    // the page came in stayed at its smallest size.
                    .font(.pitBold(24)).tracking(-0.5).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(about)
                    .font(.pitLabel(16)).foregroundStyle(Color.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if opens {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

/// One line on how often someone stuck to their plan. Profit isn't here.
private struct PlanLine: View {
    let person: FloorPerson

    var body: some View {
        words
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
    }

    private var words: Text {
        let plain = Font.custom(PitFont.regular, size: 18, relativeTo: .body)
        guard let judged = person.judged, judged > 0 else { return Text("No shared trades yet").font(plain) }
        return Text("\(person.planned ?? 0) of \(judged)").font(.pitButton(18)) + Text(" stuck to the plan").font(plain)
    }
}

/// What one person shared, newest first. The page says whose it is, so the posts don't.
struct OnePersonsPosts: View {
    let refs: [FloorItem.Ref]
    @Environment(Pit.self) private var pit

    var body: some View {
        if refs.isEmpty { BlockTitle(title: "No posts yet") }
        LazyVStack(spacing: 12) {
            ForEach(refs, id: \.self) { ref in
                if let item = pit.floor.items[ref] { FloorRow(item: item, showsPerson: false) }
            }
        }
    }
}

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
        let mine = Set(pit.floor.me?.markets ?? []), new = found.filter { !$0.following }
        let alike = new.filter { !mine.isDisjoint(with: $0.markets) },
            others = new.filter { mine.isDisjoint(with: $0.markets) }
        let all: [(String, [FloorPerson])] = [
            ("Trades what I trade", alike), (alike.isEmpty ? "People I don’t follow yet" : "Everyone else", others),
            ("People I follow", found.filter(\.following)),
        ]
        return all.filter { !$0.1.isEmpty }.map { Kin(id: $0.0, people: Set($0.1.map(\.id))) }
    }
}

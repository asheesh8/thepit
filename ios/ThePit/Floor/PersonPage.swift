import PhotosUI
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

    /// My own page, to look at the way others see it.
    private var mine: Bool { id == pit.floor.me?.id }

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            FloorBar(more: person?.blocked == false && !mine) {
                if let person {
                    Button("Report") { floor.open(.report(Reported(.person, id, by: id, name: person.name))) }
                    Button("Block", role: .destructive) { asking = true }
                }
            }
            ScrollView {
                VStack(spacing: 12) {
                    if gone { Words([.app("There’s"), .mine("nobody here"), .app("any more.")], size: 40).padding(.leading, 24).padding(.trailing, 20) }
                    if let person {
                        Block {
                            Face(name: person.name, photo: person.photo, bio: person.bio, markets: person.markets)
                            Hair()
                            if person.blocked { blocked(person) } else {
                                Kept(person: person)
                                if !mine { Hair(); reaching(person) }
                            }
                        }
                        if !person.blocked { PersonDetailsBlock(person: person) }
                        if person.blocked { ForEach(floor.groups(with: id)) { group(in: $0) } } else if let refs {
                            Shared(refs: refs)
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: floor.path.last?.page) { if floor.path.last?.page == .person(id) || floor.path.last?.page == .seen { await load() } }
        // Without a connection the page already says so, and without these two it only says less.
        .task { try? await floor.profileDetails.load(id) }
        .confirmationDialog("Block \(person?.name ?? "")?", isPresented: $asking, titleVisibility: .visible) {
            if let person {
                Button("Block \(person.name)", role: .destructive) {
                    act { try await $0.block(id, on: true) } change: { $0.blocked = true; $0.following = false; $0.followsMe = false; floor.drop(person: id); Task { await floor.loadChats() } }
                }
            }
        } message: { Text("After a block, neither of you sees what the other writes. They aren’t told. You both stay in the groups you share until one of you leaves.") }
    }

    /// Follow and Message, always both, so it is clear that one leads to the other.
    @ViewBuilder private func reaching(_ person: FloorPerson) -> some View {
        HStack(spacing: 0) {
            FillButton(label: person.following ? "Following" : person.followsMe ? "Follow back" : "Follow", on: !person.following, paper: .card, size: 17, height: 56, wide: true, selected: person.following, edge: false) {
                let on = !person.following
                act { try await $0.follow(id, on: on) } change: { $0.following = on; $0.followers = ($0.followers ?? 0) + (on ? 1 : -1) }
            }
            Color.line.frame(width: 1, height: 48).accessibilityHidden(true)
            FillButton(label: "Message", on: person.canWrite, paper: .card, size: 17, height: 56, wide: true, selected: false, edge: false, action: message)
                .disabled(!person.canWrite).opacity(person.canWrite ? 1 : 0.45)
                .accessibilityHint(person.canWrite ? "" : closed(person))
        }
        .padding(1)
        if !person.canWrite {
            Hair()
            Text(closed(person)).font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 14).padding(.vertical, 10)
        }
    }

    @ViewBuilder private func blocked(_ person: FloorPerson) -> some View {
        Text("\(person.name) is blocked. We don’t see each other.").font(.custom(PitFont.regular, size: 18, relativeTo: .body)).fixedSize(horizontal: false, vertical: true).padding(14)
        Hair()
        FillButton(label: "Unblock \(person.name)", on: false, paper: .card, size: 17, height: 56, wide: true, edge: false) { act { try await $0.block(id, on: false) } change: { $0.blocked = false } }
            .disabled(working).padding(1)
    }

    /// A block doesn't end a group, and they could still be on a call in it.
    private func group(in chat: FloorChat) -> some View {
        Block {
            HStack(spacing: 12) {
                (Text("We’re both still in ") + Text(chat.name.ended).font(.pitButton(18))).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                FillButton(label: chat.mine ? "Take them out" : "Leave it", on: false, paper: .card) { Task { _ = await pit.floor.part(chat, from: id) } }
            }
            .padding(14)
        }
    }

    /// Why Message can't be used, and what would change that.
    private func closed(_ person: FloorPerson) -> String {
        if person.following { return "\(person.name) doesn’t follow me back yet. We can chat once they do." }
        return person.followsMe ? "\(person.name) follows me. Once I follow back, we can chat." : "We can chat once we both follow each other."
    }

    private func load() async {
        guard let home = pit.floor.home else { return }
        await pit.floor.attempt {
            async let items = home.feed(of: id, following: false, before: nil)
            let found = try await home.person(id), new = try await items
            pit.floor.keep(new)
            if let found { pit.floor.met(found) }
            withAnimation(.settle) { person = found; gone = found == nil; refs = new.map(\.ref) }
            if found?.blocked == true { await pit.floor.loadChats() }
        }
    }

    private func act(_ work: @escaping (FloorHome) async throws -> Void, change: @escaping (inout FloorPerson) -> Void) {
        guard let home = pit.floor.home, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await work(home) }), var new = person { change(&new); withAnimation(.settle) { person = new } }
            working = false
        }
    }

    private func message() {
        guard let home = pit.floor.home else { return }
        Task { await pit.floor.attempt { let chat = try await home.chat(with: id); await pit.floor.loadChats(); pit.floor.open(.chat(chat)) } }
    }
}

/// A face, a name, and what they say about themselves. The top of everyone's page.
private struct Face: View {
    let name: String
    let photo: String?
    let bio: String
    let markets: [String]
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Photo(name: name, address: photo, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.pitBold(24)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                let about = [bio, markets.isEmpty ? "" : "Trades \(markets.formatted(.list(type: .and)))."].filter { !$0.isEmpty }.joined(separator: " ")
                if !about.isEmpty { Text(about).font(.pitLabel(16)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
            }
            // Takes all the width there is. Beside a Spacer a long name got half of it, and shrank.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
    }
}

/// How often someone stuck to their plan, with a mark for each of the newest trades. Profit isn't here.
private struct Kept: View {
    let person: FloorPerson
    /// Larger, on my own page.
    var mine = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let judged = person.judged ?? 0, count = judged > 0 ? "\(person.planned ?? 0) of \(judged)" : mine ? "Nothing shared yet" : "Not shared"
        if mine {
            VStack(alignment: .leading, spacing: 3) {
                Text("Stuck to the plan, trades I shared").font(.pitLabel(13)).foregroundStyle(Color.soft)
                HStack(spacing: 12) {
                    Text(count).font(.pitBold(judged > 0 ? 38 : 24)).tracking(judged > 0 ? -1.5 : -0.5).lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    if let marks = person.marks { PlanMarks(marks: marks, tall: 30) }
                }
            }
            .padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 13)
            .accessibilityElement(children: .combine)
            Hair()
            FactsRow([Fact(name: "Followers", value: "\(person.followers ?? 0)"), Fact(name: "Following", value: "\(person.follows ?? 0)")])
        } else {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Stuck to the plan").font(.pitLabel(13)).foregroundStyle(Color.soft)
                    HStack(spacing: 10) {
                        Text(count).font(.pitButton(20)).tracking(-0.3).lineLimit(1).fixedSize()
                        if let marks = person.marks { PlanMarks(marks: String(marks.suffix(13)), tall: 18) }
                    }
                }
                .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if type.isAccessibilitySize { Hair() } else { Color.line.frame(width: 1).accessibilityHidden(true) }
                FactsRow([Fact(name: "Followers", value: "\(person.followers ?? 0)")]).frame(maxWidth: type.isAccessibilitySize ? .infinity : 112)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// What someone shared, newest first.
private struct Shared: View {
    let refs: [FloorItem.Ref]
    @Environment(Pit.self) private var pit
    var body: some View {
        BlockTitle(title: refs.isEmpty ? "No posts yet" : "Posts")
        LazyVStack(spacing: 12) { ForEach(refs, id: \.self) { ref in if let item = pit.floor.items[ref] { FloorRow(item: item) } } }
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
                        if !person.bio.isEmpty || person.followsMe { Text(person.bio.isEmpty ? "Follows me" : person.bio).font(.pitLabel(15)).foregroundStyle(Color.soft).lineLimit(1) }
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
                PersonRow(person: person) { pit.floor.open(.person(person.id)) } side: { side(person) }
            }
        }
    }
}

struct PeoplePage: View {
    @Environment(Pit.self) private var pit
    @State private var search = ""
    @State private var people: [FloorPerson]?
    /// Who is under which title. Following someone doesn't move them until the page is opened again.
    private struct Kin: Identifiable { let id: String; let people: Set<UUID> }
    @State private var groups: [Kin] = []

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: pit.floor.under(pit.floor.path.last { $0.page == .people }), back: leave) {}.modifier(Settles(by: 0))
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 19, weight: .semibold)).accessibilityHidden(true)
                TextField("", text: $search, prompt: Text("Find someone by name").foregroundStyle(Color.soft))
                    .font(.custom(PitFont.regular, size: 19, relativeTo: .body)).tint(.mark).submitLabel(.search)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("Their name")
                    .onChange(of: search) { _, new in if new.count > 40 { search = String(new.prefix(40)) } }
            }
            .padding(.horizontal, 14).frame(minHeight: 52)
            .background(Color.card).overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5).allowsHitTesting(false) }
            .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 14)
            .modifier(Settles(by: 0))
            Hair().modifier(Settles(by: 0))
            ScrollView {
                VStack(spacing: 12) {
                    if let people {
                        if people.isEmpty {
                            Words(search.trimmed.isEmpty ? [.mine("Nobody else"), .app("is here yet.")] : [.app("Nobody is called"), .mine(search.trimmed + ".")], size: 30).padding(.leading, 24).padding(.trailing, 20)
                        }
                        ForEach(groups) { group in
                            BlockTitle(title: group.id)
                            PeopleBlock(people: people.filter { group.people.contains($0.id) }) { person in
                                FillButton(label: person.following ? "Following" : "Follow", on: person.following, paper: .card, size: 16) { pit.floor.follow(person, in: $people) }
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
            guard !Task.isCancelled, pit.floor.path.last?.page == .people, let home = pit.floor.home else { return }
            await pit.floor.attempt {
                let found = try await home.people(search.trimmed, .all)
                withAnimation(.settle) { people = found; groups = sorted(found) }
            }
        }
    }
    @Environment(\.leave) private var leave

    private func sorted(_ found: [FloorPerson]) -> [Kin] {
        guard search.trimmed.isEmpty else { return found.isEmpty ? [] : [Kin(id: "Found", people: Set(found.map(\.id)))] }
        let mine = Set(pit.floor.me?.markets ?? []), new = found.filter { !$0.following }
        let alike = new.filter { !mine.isDisjoint(with: $0.markets) }, others = new.filter { mine.isDisjoint(with: $0.markets) }
        let all: [(String, [FloorPerson])] = [("Trades what I trade", alike), (alike.isEmpty ? "People I don’t follow yet" : "Everyone else", others), ("People I follow", found.filter(\.following))]
        return all.filter { !$0.1.isEmpty }.map { Kin(id: $0.0, people: Set($0.1.map(\.id))) }
    }
}

struct BlockedPage: View {
    @Environment(Pit.self) private var pit
    @State private var people: [FloorPerson]?

    var body: some View {
        VStack(spacing: 0) {
            FloorBar()
            ScrollView {
                VStack(spacing: 12) {
                    if let people {
                        BlockTitle(title: "People I blocked")
                        if people.isEmpty {
                            Block { Text("I haven’t blocked anyone.").font(.custom(PitFont.regular, size: 18, relativeTo: .body)).padding(14) }
                        } else {
                            PeopleBlock(people: people) { person in
                                FillButton(label: "Unblock", on: false, paper: .card, size: 16) {
                                    guard let home = pit.floor.home else { return }
                                    Task { if await pit.floor.attempt({ try await home.block(person.id, on: false) }) { withAnimation(.settle) { self.people?.removeAll { $0.id == person.id } } } }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: pit.floor.path.last?.page) {
            guard pit.floor.path.last?.page == .blocked, let home = pit.floor.home else { return }
            await pit.floor.attempt { people = try await home.people("", .blocked) }
        }
    }
}

/// The trader's own page: how often they stuck to the plan, and behind Edit, the sentence others read.
struct MePage: View {
    private enum Part { case name, markets, bio }
    /// The website's list.
    private static let markets = ["equities", "futures", "forex", "crypto", "options"]

    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.stop) private var stop
    @State private var person: FloorPerson?
    @State private var refs: [FloorItem.Ref]?
    @State private var editing = false
    @State private var part: Part?
    @State private var text = ""
    @State private var chosen: Set<String> = []
    @State private var picked: PhotosPickerItem?
    @State private var working = false

    var body: some View {
        let floor = pit.floor
        if let me = floor.me {
            VStack(spacing: 0) {
                BackBar(to: editing ? "My page" : floor.under(stop), back: { if editing { turn { editing = false; part = nil } } else { leave() } }) {}.modifier(Settles(by: 0))
                Hair().modifier(Settles(by: 0))
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        if editing {
                            VStack(alignment: .leading, spacing: 18) {
                                Photo(name: me.name, address: me.photo, size: 88)
                                Words(sentence(me), size: 40)
                            }
                            .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 20).transition(.turn)
                        } else {
                            page(me).transition(.turn)
                        }
                    }
                }
                .modifier(Settles())
                .background { Color.ground.opacity(editing ? 0 : 1).modifier(Settles(by: 0)) }
                FloorTray(tabs: part == nil, room: editing ? TrayRoom.standard : TrayRoom.tabsAlone) {
                    if editing { VStack(alignment: .leading, spacing: 0) { answers(me) }.id(step).transition(.turn) }
                }
            }
            .task(id: floor.path.last?.id) { if floor.path.last?.id == stop?.id { await load(me) } }
            .task(id: picked) {
                guard let picked else { return }
                working = true
                if let data = try? await picked.loadTransferable(type: Data.self), let small = UIImage(data: data)?.smaller(512) { await floor.save(photo: small) } else { floor.problem = "That picture couldn’t be read. Try another one." }
                working = false
                self.picked = nil
            }
        }
    }

    private func turn(_ change: () -> Void) { withAnimation(.settle, change) }
    private var step: Int { !editing ? 0 : part == nil ? 1 : part == .name ? 2 : part == .markets ? 3 : 4 }

    private func page(_ me: FloorMe) -> some View {
        VStack(spacing: 12) {
            Block {
                Face(name: me.name, photo: me.photo, bio: me.bio, markets: me.markets)
                if let person { Hair(); Kept(person: person, mine: true) }
                Hair()
                HStack(spacing: 0) {
                    FillButton(label: "Edit my page", on: false, paper: .card, size: 16, height: 54, wide: true, edge: false) { turn { editing = true } }
                    Color.line.frame(width: 1, height: 46).accessibilityHidden(true)
                    FillButton(label: "See it as others do", on: false, paper: .card, size: 16, height: 54, wide: true, edge: false) { pit.floor.open(.seen) }
                }
                .padding(1)
            }
            Block {
                WhyAndBadgesRows()
                Hair()
                BlockRow(name: "People I blocked") { pit.floor.open(.blocked) }
            }
            if let refs {
                Shared(refs: refs)
                if refs.isEmpty { FillButton(label: "Share one from my log", on: true, height: 56, wide: true, selected: false) { pit.floor.path = []; pit.show(.trades) }.padding(.horizontal, 12) }
            }
        }
        .padding(.top, 12).padding(.bottom, 20)
    }

    private func load(_ me: FloorMe) async {
        guard let home = pit.floor.home else { return }
        await pit.floor.attempt {
            async let items = home.feed(of: me.id, following: false, before: nil)
            let found = try await home.person(me.id), new = try await items
            pit.floor.keep(new)
            turn { person = found; refs = new.map(\.ref) }
        }
    }

    @ViewBuilder private func answers(_ me: FloorMe) -> some View {
        switch part {
        case nil:
            Answer(label: "My name", size: 34, height: 54) { text = me.name; turn { part = .name } }
            Answer(label: "What I trade", size: 34, height: 54) { chosen = Set(me.markets); turn { part = .markets } }
            Answer(label: "About me", size: 34, height: 54) { text = me.bio; turn { part = .bio } }
            PhotosPicker(selection: $picked, matching: .images) {
                Text(working ? "Sending my photo" : "My photo").font(.pitBold(34)).tracking(-0.85).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
            }
            .disabled(working)
            Answer(label: "What shaped me", size: 34, height: 54) { pit.floor.open(.resourceLinks(of: me.id, name: me.name)) }
            .padding(.bottom, 8)
            Rule(faint: true)
        case .name:
            FloorTyping(label: "My name", text: $text, limit: 30).textInputAutocapitalization(.never).autocorrectionDisabled()
            Text("Small letters, numbers and _. It changes on the website too.").font(.pitLabel(15)).padding(.top, 8)
            ending(ready: clean.count >= 3) { $0.name = clean }
        case .markets:
            ForEach(Self.markets, id: \.self) { market in
                let on = chosen.contains(market)
                Button { if on { chosen.remove(market) } else { chosen.insert(market) } } label: {
                    HStack {
                        Text(market).font(on ? .pitBold(34) : .custom(PitFont.regular, fixedSize: 34)).tracking(-0.85)
                        Spacer()
                        if on { Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true) }
                    }
                    .frame(minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).accessibilityLabel(market).accessibilityAddTraits(on ? .isSelected : [])
            }
            ending(ready: true) { $0.markets = Self.markets.filter(chosen.contains) }
        case .bio:
            FloorTyping(label: "How I trade, in a line or two", text: $text, limit: 160)
            ending(ready: true) { $0.bio = text.trimmed }
        }
    }

    private var clean: String { text.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "_" } }

    private func sentence(_ me: FloorMe) -> [Phrase] {
        let name = part == .name ? clean : me.name, markets = part == .markets ? Self.markets.filter(chosen.contains) : me.markets, bio = part == .bio ? text.trimmed : me.bio
        return [.app("I’m"), .mine(name.isEmpty ? "…" : name + "."), .app("I trade"), .mine(markets.isEmpty ? "something I haven’t said." : markets.formatted(.list(type: .and)) + ".")] + (bio.isEmpty ? [] : [.mine(bio)])
    }

    private func ending(ready: Bool, _ change: @escaping (inout FloorMe) -> Void) -> some View {
        HStack(spacing: 20) {
            Plain(label: "Cancel") { turn { part = nil } }
            Main(label: "Keep it") {
                guard var new = pit.floor.me, !working else { return }
                change(&new)
                working = true
                Task { if await pit.floor.save(new) { turn { part = nil } }; working = false }
            }
            .disabled(!ready || working)
        }
        .padding(.vertical, 10)
    }
}

extension UIImage {
    /// A JPEG no wider or taller than this, without the place and time a camera adds.
    func smaller(_ side: CGFloat) -> Data? {
        let share = min(1, side / max(size.width, size.height, 1)), new = CGSize(width: size.width * share, height: size.height * share)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: new, format: format).jpegData(withCompressionQuality: 0.8) { _ in draw(in: CGRect(origin: .zero, size: new)) }
    }
}

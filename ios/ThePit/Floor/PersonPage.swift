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

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            FloorTop(aside: person?.blocked == false ? "Report or block" : nil) { asking = true }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 16) {
                        if gone { Words([.app("There’s"), .mine("nobody here"), .app("any more.")], size: 60) }
                        if let person {
                            Photo(name: person.name, address: person.photo, size: 88)
                            Words(headline(person), size: person.name.count > 12 ? 34 : 40)
                            if !person.blocked { About(person: person) }
                            PersonExtras(person: person)
                        }
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                    if person?.blocked == true { ForEach(floor.groups(with: id)) { group(in: $0) } }
                    if person?.blocked != true {
                        LazyVStack(spacing: 12) { ForEach(refs ?? [], id: \.self) { ref in if let item = floor.items[ref] { FloorRow(item: item) } } }.padding(.vertical, refs?.isEmpty == false ? 12 : 0).background(Color.ground)
                    }
                }
                .modifier(Settles())
            }
            FloorTray {
                if let person {
                    if person.blocked {
                        Main(label: "Unblock \(person.name)") { act { try await $0.block(id, on: false) } change: { $0.blocked = false } }.disabled(working).padding(.bottom, 10)
                    } else {
                        HStack(spacing: 12) {
                            if person.canWrite { Main(label: "Message", action: message).transition(.opacity) }
                            FillButton(label: person.following ? "Following" : person.followsMe ? "Follow back" : "Follow", on: !person.following, ink: .panelInk, paper: .panel, size: 21, height: 58, wide: true, selected: person.following) {
                                let on = !person.following
                                act { try await $0.follow(id, on: on) } change: { $0.following = on; $0.followers = ($0.followers ?? 0) + (on ? 1 : -1) }
                            }
                        }
                        .padding(.bottom, 10)
                        if !person.canWrite { Text(closed(person)).font(.pitLabel(15)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10).transition(.turn) }
                    }
                    Rule(faint: true)
                }
            }
        }
        .task(id: floor.path.last?.page) { if floor.path.last?.page == .person(id) { await load() } }
        .confirmationDialog(person?.name ?? "", isPresented: $asking, titleVisibility: .visible) {
            if let person {
                Button("Report \(person.name)") { floor.open(.report(Reported(.person, id, by: id, name: person.name))) }
                Button("Block \(person.name)", role: .destructive) {
                    act { try await $0.block(id, on: true) } change: { $0.blocked = true; $0.following = false; $0.followsMe = false; floor.drop(person: id); Task { await floor.load(.chats) } }
                }
            }
        } message: { Text("After a block, neither of you sees what the other writes. They aren’t told. You both stay in the groups you share until one of you leaves.") }
    }

    /// A block doesn't end a group, and they could still be on a call in it.
    private func group(in chat: FloorChat) -> some View {
        HStack(spacing: 12) {
            Words([.app("We’re both still in"), .mine(chat.name.ended)], size: 25)
            Spacer(minLength: 0)
            FillButton(label: chat.mine ? "Take them out" : "Leave it", on: false) { Task { _ = await pit.floor.part(chat, from: id) } }
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 14)
        .overlay(alignment: .top) { Hair() }
    }

    /// Why there is no Message button, and what would bring it.
    private func closed(_ person: FloorPerson) -> String {
        if person.following { return "\(person.name) doesn’t follow me back yet. We can write to each other once they do." }
        return person.followsMe ? "If I follow back, we can write to each other." : "We can write to each other once we both follow each other."
    }

    private func headline(_ person: FloorPerson) -> [Phrase] {
        if person.blocked { return [.mine(person.name), .app("is blocked. We don’t see each other.")] }
        guard let judged = person.judged, let planned = person.planned, judged > 0 else { return [.mine(person.name), .app("hasn’t shared a plan to stick to yet.")] }
        return [.mine(person.name), .app("stuck to the plan on"), .mine("\(planned) of \(judged)"), .app(judged == 1 ? "shared trade." : "shared trades.")]
    }

    private func load() async {
        guard let home = pit.floor.home else { return }
        await pit.floor.attempt {
            async let items = home.feed(of: id, following: false, before: nil)
            let found = try await home.person(id), new = try await items
            pit.floor.keep(new)
            withAnimation(.settle) { person = found; gone = found == nil; refs = new.map(\.ref) }
            if found?.blocked == true { await pit.floor.load(.chats) }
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
        Task { await pit.floor.attempt { let chat = try await home.chat(with: id); await pit.floor.load(.chats); pit.floor.open(.chat(chat)) } }
    }
}

/// What they said about themselves, and the small facts. The same on everyone's page.
private struct About: View {
    let person: FloorPerson
    var mine = false
    var body: some View {
        if !person.bio.isEmpty { Written(text: person.bio, size: 20) }
        Text([mine ? "\(person.name)." : nil, person.markets.isEmpty ? nil : "Trades \(person.markets.formatted(.list(type: .and))).", "\((person.followers ?? 0).of("follower")).", person.followsMe ? "Follows me." : nil].compactMap { $0 }.joined(separator: " "))
            .font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
    }
}

/// A name on a line, with what they said about themselves.
struct PersonRow<Side: View>: View {
    let person: FloorPerson
    let action: () -> Void
    @ViewBuilder var side: Side
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Photo(name: person.name, address: person.photo, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name).font(.pitBold(22)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.6)
                        if !person.bio.isEmpty || person.followsMe { Text(person.bio.isEmpty ? "Follows me" : person.bio).font(.pitLabel(15)).foregroundStyle(Color.soft).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 68).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            side
        }
        .padding(.leading, 24).padding(.trailing, 20)
        .overlay(alignment: .top) { Hair() }
    }
}

struct PeoplePage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var search = ""
    @State private var people: [FloorPerson]?

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: "Find someone") { Button("Done", action: leave).buttonStyle(Reach(.trailing)) }.modifier(Settles(by: 0))
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let people, people.isEmpty {
                        Words([.app("Nobody is called"), .mine(search.trimmed + ".")], size: 50).padding(.leading, 24).padding(.trailing, 20)
                    }
                    ForEach(people ?? []) { person in
                        PersonRow(person: person) { pit.floor.open(.person(person.id)) } side: {
                            FillButton(label: person.following ? "Following" : "Follow", on: person.following) { pit.floor.follow(person, in: $people) }
                        }
                    }
                }
                .modifier(Settles())
            }
            .scrollDismissesKeyboard(.immediately)
            FloorTray {
                Typing(label: "Their name", text: $search, limit: 40, focus: false).textInputAutocapitalization(.never).autocorrectionDisabled().padding(.bottom, 14)
            }
        }
        .task(id: [search, "\(pit.floor.path.last?.page == .people)"]) {
            // Waits for a pause in the typing.
            if people != nil { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled, pit.floor.path.last?.page == .people, let home = pit.floor.home else { return }
            await pit.floor.attempt { let found = try await home.people(search.trimmed, .all); withAnimation(.settle) { people = found } }
        }
    }

}

struct BlockedPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var people: [FloorPerson]?

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: "People I blocked") { Button("Done", action: leave).buttonStyle(Reach(.trailing)) }.modifier(Settles(by: 0))
            ScrollView {
                VStack(spacing: 0) {
                    if people?.isEmpty == true { Words([.app("I haven’t blocked"), .mine("anyone.")], size: 60).padding(.leading, 24).padding(.trailing, 20) }
                    ForEach(people ?? []) { person in
                        PersonRow(person: person) { pit.floor.open(.person(person.id)) } side: {
                            FillButton(label: "Unblock", on: false) {
                                guard let home = pit.floor.home else { return }
                                Task { if await pit.floor.attempt({ try await home.block(person.id, on: false) }) { withAnimation(.settle) { people?.removeAll { $0.id == person.id } } } }
                            }
                        }
                    }
                }
                .modifier(Settles())
            }
            FloorTray {}
        }
        .task(id: pit.floor.path.last?.page) {
            guard pit.floor.path.last?.page == .blocked, let home = pit.floor.home else { return }
            await pit.floor.attempt { people = try await home.people("", .blocked) }
        }
    }
}

/// The trader's own page: what everyone else sees, and behind one word, the sentence they can change.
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
                HStack {
                    Text("My page")
                    Spacer()
                    Button("Done") { if editing { turn { editing = false; part = nil } } else { leave() } }.buttonStyle(Reach(.trailing))
                }
                .font(.pitLabel(15)).foregroundStyle(Color.soft).frame(minHeight: 44).padding(.horizontal, 24).modifier(Settles(by: 0))
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        if editing {
                            VStack(alignment: .leading, spacing: 18) {
                                Photo(name: me.name, address: me.photo, size: 88)
                                Words(sentence(me), size: 40)
                            }
                            .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20).transition(.turn)
                        } else {
                            page(me).transition(.turn)
                        }
                    }
                }
                .modifier(Settles())
                FloorTray(tabs: part == nil) {
                    VStack(alignment: .leading, spacing: 0) { answers(me) }.id(step).transition(.turn)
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

    /// The way others see it, in my words.
    private func page(_ me: FloorMe) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Photo(name: me.name, address: me.photo, size: 88)
                if let person {
                    Words(headline(person), size: 40)
                    About(person: FloorPerson(id: me.id, name: me.name, bio: me.bio, markets: me.markets, followers: person.followers), mine: true)
                    PersonExtras(person: person)
                    MyBadges()
                    if refs?.isEmpty == true { FillButton(label: "Share one from my log", on: false) { pit.floor.path = []; pit.show(.log) } }
                }
            }
            .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            LazyVStack(spacing: 12) { ForEach(refs ?? [], id: \.self) { ref in if let item = pit.floor.items[ref] { FloorRow(item: item) } } }.padding(.vertical, refs?.isEmpty == false ? 12 : 0).background(Color.ground)
        }
    }

    private func headline(_ person: FloorPerson) -> [Phrase] {
        guard let judged = person.judged, let planned = person.planned, judged > 0 else { return [.app("I haven’t shared"), .mine("a trade"), .app("yet.")] }
        return [.app("I stuck to the plan on"), .mine("\(planned) of \(judged)"), .app(judged == 1 ? "shared trade." : "shared trades.")]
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
        case nil where !editing:
            HStack {
                Plain(label: "Edit") { turn { editing = true } }
                Spacer()
                Plain(label: "People I blocked") { pit.floor.open(.blocked) }
            }
            Rule(faint: true)
        case nil:
            Answer(label: "My name", size: 34, height: 54) { text = me.name; turn { part = .name } }
            Answer(label: "What I trade", size: 34, height: 54) { chosen = Set(me.markets); turn { part = .markets } }
            Answer(label: "About me", size: 34, height: 54) { text = me.bio; turn { part = .bio } }
            PhotosPicker(selection: $picked, matching: .images) {
                Text(working ? "Sending my photo" : "My photo").font(.pitBold(34)).tracking(-0.85).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
            }
            .disabled(working)
            MyExtraRows()
            Rule(faint: true)
        case .name:
            Typing(label: "My name", text: $text, limit: 30).textInputAutocapitalization(.never).autocorrectionDisabled()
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
            Typing(label: "How I trade, in a line or two", text: $text, limit: 160)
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

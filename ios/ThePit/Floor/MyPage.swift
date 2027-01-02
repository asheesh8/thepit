import PhotosUI
import SwiftUI

/// The trader's own page: how often they stuck to the plan, and the way to everything else of theirs.
/// Signed out there is no profile, only the way to sign in and what is kept on this iPhone.
struct MyPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.stop) private var stop
    @State private var person: FloorPerson?

    private var isSignedIn: Bool { pit.floor.service?.isOpen == true }

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: pit.floor.under(stop), back: leave) {
                Button("Settings") { pit.page = .settings }.buttonStyle(Reach(.trailing))
            }
            .modifier(Settles(by: 0))
            Group {
                if isSignedIn { Hair() } else { PageTitle(text: "My page") }
            }
            .modifier(Settles(by: 0))
            ScrollView {
                VStack(spacing: 12) {
                    if !isSignedIn {
                        // Without a server there is nothing to sign in to.
                        if pit.sync.server != nil { Block { AccountRow() } }
                        Block { WhyAndBadgesRows() }
                    } else if let me = pit.floor.me {
                        Block {
                            Button {
                                pit.floor.open(.editMe)
                            } label: {
                                Face(name: me.name, photo: me.photo, about: followersLine, opens: true)
                            }
                            .buttonStyle(Pressed())
                            .accessibilityHint("Opens what I can change")
                            if let person {
                                Hair()
                                MyPlanCount(person: person)
                            }
                        }
                        Block {
                            BlockRow(name: "My posts") { pit.floor.open(.myPosts) }
                            Hair()
                            WhyAndBadgesRows()
                        }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: Visit(isOnTop: pit.floor.path.last?.page == .me, isSignedIn: isSignedIn)) {
            guard pit.floor.path.last?.page == .me, pit.floor.service != nil else { return }
            // Opened from another tab, the Floor may not know yet who is signed in.
            await pit.floor.enter()
            await load()
        }
    }

    /// What makes the page ask the server again: coming back to it, and signing in or out.
    private struct Visit: Equatable {
        let isOnTop: Bool
        let isSignedIn: Bool
    }

    private var followersLine: String {
        guard let person else { return " " }
        return "\((person.followers ?? 0).of("follower")), \(person.follows ?? 0) following"
    }

    private func load() async {
        guard let service = pit.floor.service, let me = pit.floor.me else { return }
        await pit.floor.attempt {
            let found = try await service.person(me.id)
            withAnimation(.settle) { person = found }
        }
    }
}

/// The one large thing on my page. Profit isn't here.
private struct MyPlanCount: View {
    let person: FloorPerson

    var body: some View {
        let judged = person.judged ?? 0
        VStack(alignment: .leading, spacing: 0) {
            if judged > 0 {
                Text("\(person.planned ?? 0) of \(judged)")
                    .font(.pitBold(64)).tracking(-3.5).lineLimit(1).minimumScaleFactor(0.5)
                Text(judged == 1 ? "shared trade stuck to the plan" : "shared trades stuck to the plan")
                    .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                    .padding(.top, 4)
            } else {
                Text("No shared trades yet").font(.pitBold(28)).tracking(-0.7)
                Text("Share one from my log, and this counts how often I stuck to the plan.")
                    .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// What I shared, the way it stands in the feed.
struct MyPostsPage: View {
    @Environment(Pit.self) private var pit
    @State private var refs: [FloorItem.Ref]?

    var body: some View {
        VStack(spacing: 0) {
            FloorBar(title: "My posts")
            ScrollView {
                VStack(spacing: 12) {
                    if let refs {
                        OnePersonsPosts(refs: refs)
                        if refs.isEmpty { shareOne }
                    }
                }
                .padding(.top, 12).padding(.bottom, 20)
                .modifier(Settles())
            }
            .modifier(Grounded())
            FloorTray(room: TrayRoom.tabsAlone) {}
        }
        .task(id: pit.floor.path.last?.page) { if pit.floor.path.last?.page == .myPosts { await load() } }
    }

    private var shareOne: some View {
        FillButton(label: "Share one from my log", on: true, height: 56, wide: true, selected: false) {
            pit.floor.path = []
            pit.show(.trades)
        }
        .padding(.horizontal, 12)
    }

    private func load() async {
        guard let service = pit.floor.service, let me = pit.floor.me else { return }
        await pit.floor.attempt {
            let items = try await service.feed(of: me.id, following: false, before: nil)
            pit.floor.keep(items)
            withAnimation(.settle) { refs = items.map(\.ref) }
        }
    }
}

/// What others read about me. Each row opens its own question, asked under the sentence it changes.
struct EditMyPage: View {
    private enum Part { case name, markets, bio }
    /// The website's list.
    private static let markets = ["equities", "futures", "forex", "crypto", "options"]

    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.stop) private var stop
    /// The row that is open. Nil shows all of them.
    @State private var part: Part?
    @State private var text = ""
    @State private var chosen: Set<String> = []
    @State private var picked: PhotosPickerItem?
    @State private var isSaving = false
    @State private var isSendingPhoto = false

    var body: some View {
        if let me = pit.floor.me {
            VStack(spacing: 0) {
                BackBar(to: part == nil ? pit.floor.under(stop) : "Edit my page", back: back) {}
                    .modifier(Settles(by: 0))
                Group {
                    if part == nil { PageTitle(text: "Edit my page").transition(.turn) } else { Hair() }
                }
                .modifier(Settles(by: 0))
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        if part == nil {
                            rows(me).transition(.turn)
                        } else {
                            Words(sentence(me), size: 40)
                                .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 20)
                                .transition(.turn)
                        }
                    }
                }
                .modifier(Settles())
                .background { Color.ground.opacity(part == nil ? 1 : 0).modifier(Settles(by: 0)) }
                FloorTray(tabs: part == nil, room: part == nil ? TrayRoom.tabsAlone : TrayRoom.standard) {
                    if let part {
                        VStack(alignment: .leading, spacing: 0) { question(part) }.id(part).transition(.turn)
                    }
                }
            }
            .task(id: picked) { await sendPhoto() }
        }
    }

    private func turn(_ change: () -> Void) { withAnimation(.settle, change) }

    private func back() {
        if part == nil { leave() } else { turn { part = nil } }
    }

    // MARK: All the rows

    private func rows(_ me: FloorMe) -> some View {
        VStack(spacing: 12) {
            Block {
                photoRow(me)
                Hair()
                BlockRow(name: "My name", value: me.name) { open(.name, from: me) }
                Hair()
                BlockRow(name: "What I trade", value: marketsValue(me.markets)) { open(.markets, from: me) }
                Hair()
                // A bio can be two lines long, so it goes under its name instead of beside it.
                if me.bio.isEmpty {
                    BlockRow(name: "About me", value: "Nothing yet") { open(.bio, from: me) }
                } else {
                    BlockRow(name: "About me", value: me.bio, style: .over) { open(.bio, from: me) }
                }
            }
            Block {
                BlockRow(name: "What shaped me") { pit.floor.open(.resourceLinks(of: me.id, name: me.name)) }
                Hair()
                BlockRow(name: "See it as others do") { pit.floor.open(.seen) }
            }
        }
        .padding(.top, 12).padding(.bottom, 20)
    }

    private func photoRow(_ me: FloorMe) -> some View {
        PhotosPicker(selection: $picked, matching: .images) {
            HStack(spacing: 10) {
                Text(isSendingPhoto ? "Sending my photo" : "My photo")
                    .font(.custom(PitFont.regular, size: 19, relativeTo: .body))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Photo(name: me.name, address: me.photo, size: 44)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .disabled(isSendingPhoto)
        .accessibilityLabel(isSendingPhoto ? "Sending my photo" : "My photo")
    }

    private func marketsValue(_ markets: [String]) -> String {
        switch markets.count {
        case 0: "Not said"
        case 1, 2: markets.formatted(.list(type: .and))
        default: "\(markets.count) markets"
        }
    }

    private func open(_ part: Part, from me: FloorMe) {
        switch part {
        case .name: text = me.name
        case .markets: chosen = Set(me.markets)
        case .bio: text = me.bio
        }
        turn { self.part = part }
    }

    private func sendPhoto() async {
        guard let picked else { return }
        isSendingPhoto = true
        if let data = try? await picked.loadTransferable(type: Data.self), let small = UIImage(data: data)?.smaller(512)
        {
            await pit.floor.save(photo: small)
        } else {
            pit.floor.problem = "That picture couldn’t be read. Try another one."
        }
        isSendingPhoto = false
        self.picked = nil
    }

    // MARK: One question

    @ViewBuilder private func question(_ part: Part) -> some View {
        switch part {
        case .name:
            FloorTyping(label: "My name", text: $text, limit: 30)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Text("Small letters, numbers and _. It changes on the website too.").font(.pitLabel(15)).padding(.top, 8)
            ending(ready: usableName.count >= 3) { $0.name = usableName }
        case .markets:
            ForEach(Self.markets, id: \.self) { marketChoice($0) }
            ending(ready: true) { $0.markets = chosenMarkets }
        case .bio:
            FloorTyping(label: "How I trade, in a line or two", text: $text, limit: 160)
            ending(ready: true) { $0.bio = text.trimmed }
        }
    }

    private func marketChoice(_ market: String) -> some View {
        let isChosen = chosen.contains(market)
        return Button {
            chosen.formSymmetricDifference([market])
        } label: {
            HStack {
                Text(market)
                    .font(isChosen ? .pitBold(34) : .custom(PitFont.regular, fixedSize: 34)).tracking(-0.85)
                Spacer()
                if isChosen {
                    Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(market)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func ending(ready: Bool, _ change: @escaping (inout FloorMe) -> Void) -> some View {
        HStack(spacing: 20) {
            Plain(label: "Cancel") { turn { part = nil } }
            Main(label: "Keep it") { save(change) }.disabled(!ready || isSaving)
        }
        .padding(.vertical, 10)
    }

    private func save(_ change: (inout FloorMe) -> Void) {
        guard var new = pit.floor.me, !isSaving else { return }
        change(&new)
        isSaving = true
        Task {
            if await pit.floor.save(new) { turn { part = nil } }
            isSaving = false
        }
    }

    // MARK: What is being typed

    private var chosenMarkets: [String] { Self.markets.filter(chosen.contains) }

    /// What the website accepts in a username.
    private var usableName: String {
        text.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "_" }
    }

    /// The page as one sentence, with the open part as it would be.
    private func sentence(_ me: FloorMe) -> [Phrase] {
        let name = part == .name ? usableName : me.name
        let markets = part == .markets ? chosenMarkets : me.markets
        let bio = part == .bio ? text.trimmed : me.bio
        let trades = markets.isEmpty ? "something I haven’t said" : markets.formatted(.list(type: .and))
        var sentence: [Phrase] = [
            .app("I’m"), .mine(name.isEmpty ? "…" : name + "."),
            .app("I trade"), .mine(trades + "."),
        ]
        if !bio.isEmpty { sentence.append(.mine(bio)) }
        return sentence
    }
}

extension UIImage {
    /// A JPEG no wider or taller than this, without the place and time a camera adds.
    func smaller(_ side: CGFloat) -> Data? {
        let share = min(1, side / max(size.width, size.height, 1)),
            new = CGSize(width: size.width * share, height: size.height * share)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: new, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            draw(in: CGRect(origin: .zero, size: new))
        }
    }
}

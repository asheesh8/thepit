import SwiftUI

/// Community Needs: what traders asked the app to do, and what became of it.
struct NeedsPage: View {
    @Environment(Pit.self) private var pit
    @Namespace private var line

    var body: some View {
        let extras = pit.floor.extras, needs = extras.needs?.filter { extras.shelf.holds($0.status) }
        VStack(spacing: 0) {
            TopBar(left: "Community Needs") { Button("Done") { pit.show(.review); pit.page = .settings; pit.floor.path = [] }.buttonStyle(Reach(.trailing)) }.foregroundStyle(Color.soft).modifier(Settles(by: 0))
            HStack(spacing: 22) {
                ForEach(Need.Shelf.allCases, id: \.self) { shelf in
                    let here = extras.shelf == shelf
                    Button { withAnimation(.settle) { extras.shelf = shelf } } label: {
                        Text(shelf.rawValue).font(here ? .pitBold(24) : .custom(PitFont.regular, fixedSize: 24)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.7)
                            .overlay(alignment: .bottom) { if here { Color.mark.frame(height: 3).offset(y: 3).matchedGeometryEffect(id: "line", in: line) } }
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .foregroundStyle(here ? Color.ink : Color.soft)
                    .buttonStyle(Pressed()).accessibilityAddTraits(here ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24).padding(.bottom, 4).modifier(Settles(by: 0))
            Hair().modifier(Settles(by: 0))
            ScrollView {
                if needs?.isEmpty == true {
                    Words(empty(extras.shelf), size: 40).padding(.leading, 24).padding(.trailing, 20).padding(.top, 16)
                }
                LazyVStack(spacing: 12) { ForEach(needs ?? []) { NeedCard(need: $0) } }.padding(.vertical, 12).id(extras.shelf).transition(.opacity)
            }
            .refreshable { await load() }
            .background(Color.ground)
            .modifier(Settles())
            FloorTray {
                Shout(label: "Ask for something", size: 28) { pit.floor.open(.askNeed) }
                Rule(faint: true)
            }
        }
        .task(id: pit.floor.path.last?.page) { if pit.floor.path.last?.page == .needs { await load() } }
    }

    private func load() async { await pit.floor.attempt { try await pit.floor.extras.loadNeeds() } }

    private func empty(_ shelf: Need.Shelf) -> [Phrase] {
        switch shelf {
        case .wanted: [.app("Nobody has asked for"), .mine("anything yet.")]
        case .built: [.app("Nothing here is"), .mine("built yet.")]
        case .notNow: [.app("Nothing was"), .mine("turned down.")]
        }
    }
}

/// One request, drawn like a post: who and when, what they need, then where it stands and how many want it too.
private struct NeedCard: View {
    let need: Need
    /// In the list a tap opens it. On its own page it is already open.
    var opens = true
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { pit.floor.open(opens ? .need(need.id) : .person(need.by)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Byline(name: need.name.isEmpty ? "Someone" : need.name, note: need.by == pit.floor.me?.id ? "I asked for this" : "Asked for this", at: need.at).padding(.vertical, 11)
                    if opens { title }
                }
                .padding(.horizontal, 14).contentShape(Rectangle())
            }
            .buttonStyle(Pressed()).accessibilityHint(opens ? "Opens it" : "Opens their page")
            if !opens {
                VStack(alignment: .leading, spacing: 0) {
                    title
                    if !need.details.isEmpty { Text(need.details).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).tracking(-0.1).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14) }
                }
                .padding(.horizontal, 14)
            }
            Hair()
            HStack(spacing: 0) {
                StatusWord(status: need.status).frame(maxWidth: .infinity, minHeight: 46)
                if opens {
                    Color.line.frame(width: 1, height: 46).accessibilityHidden(true)
                    WantButton(need: need)
                }
            }
            .padding(.trailing, 1).padding(.bottom, 1)
        }
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) }
        .padding(.horizontal, 12)
    }

    private var title: some View {
        Text(need.title).font(.pitButton(opens ? 21 : 26)).tracking(-0.4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
    }
}

/// Where it stands. A small square fills up as it gets closer.
private struct StatusWord: View {
    let status: Need.Status
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(.clear).frame(width: 16, height: 16)
                .overlay { Filling(amount: amount).fill(Color.ink) }
                .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
                .accessibilityHidden(true)
            Text(status.label.prefix(1).uppercased() + status.label.dropFirst()).font(.pitButton(16)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
    private var amount: CGFloat {
        switch status {
        case .open, .declined: 0
        case .planned: 0.35
        case .building: 0.65
        case .shipped: 1
        }
    }
}

/// Votes end once something is built or turned down.
private struct WantButton: View {
    let need: Need
    var big = false
    @Environment(Pit.self) private var pit

    private var label: String { need.votes == 0 ? "Me too" : "Me too \(need.votes)" }

    var body: some View {
        if !Need.Shelf.wanted.holds(need.status) {
            Text(need.votes == 1 ? "1 wanted it" : "\(need.votes) wanted it").font(.pitButton(16)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 46)
        } else if big {
            FillButton(label: label, on: need.mine, ink: .panelInk, paper: .panel, size: 21, height: 58, wide: true) { pit.floor.extras.want(need, pit.floor) }
        } else {
            FillButton(label: label, on: need.mine, paper: .card, size: 16, height: 54, wide: true, edge: false) { pit.floor.extras.want(need, pit.floor) }
        }
    }
}

struct NeedPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var removing = false
    @State private var choosing = false

    var body: some View {
        let extras = pit.floor.extras, need = extras.need(id), mine = need?.by == pit.floor.me?.id
        VStack(spacing: 0) {
            FloorTop()
            Hair().modifier(Settles(by: 0))
            ScrollView {
                if let need {
                    NeedCard(need: need, opens: false).padding(.vertical, 12)
                } else {
                    Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 40).padding(.leading, 24).padding(.trailing, 20).padding(.top, 16)
                }
            }
            .background(Color.ground)
            .modifier(Settles())
            FloorTray {
                if let need {
                    WantButton(need: need, big: true)
                    HStack {
                        if extras.owner { Plain(label: "Change its status") { choosing = true } }
                        Spacer(minLength: 12)
                        if mine || extras.owner { Plain(label: "Take it down") { removing = true } } else { Plain(label: "Report") { pit.floor.open(.report(Reported(.need, id, by: need.by, name: need.name))) } }
                    }
                    Rule(faint: true)
                }
            }
        }
        // Gone after it was reported.
        .task(id: pit.floor.path.last?.page) { if pit.floor.path.last?.page == .need(id) { await pit.floor.attempt { try await extras.loadNeeds() } } }
        .confirmationDialog("Take this down?", isPresented: $removing, titleVisibility: .visible) {
            Button("Take it down", role: .destructive) { remove() }
        } message: { Text("Everyone’s “me too” goes with it.") }
        .confirmationDialog("Where does it stand?", isPresented: $choosing, titleVisibility: .visible) {
            ForEach(Need.Status.allCases, id: \.self) { status in Button(status.label.prefix(1).uppercased() + status.label.dropFirst()) { set(status) } }
        }
    }

    private func set(_ status: Need.Status) {
        guard let home = pit.floor.extras.home else { return }
        Task { if await pit.floor.attempt({ try await home.set(id, status) }) { withAnimation(.settle) { pit.floor.extras.change(id) { $0.status = status } } } }
    }
    private func remove() {
        guard let home = pit.floor.extras.home else { return }
        Task { if await pit.floor.attempt({ try await home.remove(need: id) }) { leave(); pit.floor.extras.drop(need: id) } }
    }
}

/// Two short questions. Someone else may have asked already, so that shows while they type.
struct AskNeedPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var title = ""
    @State private var details = ""
    @State private var second = false
    @State private var working = false

    var body: some View {
        Group {
            if second {
                SayPage(left: "Ask for something", lead: "It would help me because", prompt: "I trade London", text: $details, limit: 300, back: { second = false }, cancel: leave) {
                    Main(label: working ? "Asking" : details.trimmed.isEmpty ? "Ask without a reason" : "Ask for it", action: ask).disabled(working).padding(.bottom, 12)
                }
            } else {
                SayPage(left: "Ask for something", lead: "I need", prompt: "to filter my log", text: $title, limit: Need.longestTitle, cancel: leave) {
                    if let same = Need.like(title, in: pit.floor.extras.needs ?? []).first {
                        Button { pit.floor.open(.need(same.id)) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Already asked for. Is this it?").font(.pitLabel(15))
                                Text(same.title).font(.pitButton(20)).lineLimit(2).multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(Pressed()).padding(.bottom, 12)
                    }
                    Main(label: "Next") { second = true }.disabled(title.trimmed.isEmpty).padding(.bottom, 12)
                }
            }
        }
        .modifier(Settles(by: 0))
    }

    private func ask() {
        guard let home = pit.floor.extras.home, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ _ = try await home.ask(title.trimmed.prefix(1).uppercased() + title.trimmed.dropFirst(), because: details.trimmed); try await pit.floor.extras.loadNeeds() }) {
                pit.floor.extras.shelf = .wanted
                leave()
            }
            working = false
        }
    }
}

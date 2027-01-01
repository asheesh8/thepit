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
                LazyVStack(spacing: 12) { ForEach(needs ?? []) { NeedRow(need: $0) } }.padding(.vertical, 12).id(extras.shelf).transition(.opacity)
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

/// One request: the box on the left says how many want it, and a tap there adds me. The rest opens it.
private struct NeedRow: View {
    let need: Need
    @Environment(Pit.self) private var pit

    private var asked: String { need.by == pit.floor.me?.id ? "I asked" : "\(need.name.isEmpty ? "Someone" : need.name) asked" }
    /// Nothing while it is only waiting.
    private var status: String {
        let label = need.status.label
        return need.status == .open ? "" : " · " + label.prefix(1).uppercased() + String(label.dropFirst())
    }

    var body: some View {
        HStack(spacing: 0) {
            VoteBox(need: need)
            Color.line.frame(width: 1).accessibilityHidden(true)
            Button { pit.floor.open(.need(need.id)) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(need.title).font(.pitButton(19)).tracking(-0.2).foregroundStyle(Color.ink)
                    (Text(asked) + Text(verbatim: status).font(.pitButton(15)).foregroundColor(.ink))
                        .font(.pitLabel(15)).foregroundStyle(Color.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(Pressed()).accessibilityHint("Opens it")
        }
        .fixedSize(horizontal: false, vertical: true)
        .modifier(Block())
    }
}

/// On its own page: who and when, all of it, and where it stands.
private struct NeedCard: View {
    let need: Need
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { pit.floor.open(.person(need.by)) } label: { Byline(name: need.name.isEmpty ? "Someone" : need.name, note: "Asked for this", at: need.at).padding(.horizontal, 14).padding(.vertical, 11) }
                .buttonStyle(Pressed()).accessibilityHint("Opens their page")
            VStack(alignment: .leading, spacing: 10) {
                Text(need.title).font(.pitButton(26)).tracking(-0.5)
                if !need.details.isEmpty { Text(need.details).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).tracking(-0.1) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 14).padding(.bottom, 14)
            Hair()
            StatusWord(status: need.status).padding(.horizontal, 14).frame(minHeight: 46)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Block())
    }
}

private struct Block: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(Color.ink).background(Color.card)
            .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) }
            .padding(.horizontal, 12)
    }
}

/// How many want it. Filled in once I do. Votes end when something is built or turned down.
private struct VoteBox: View {
    let need: Need
    @Environment(Pit.self) private var pit

    var body: some View {
        if Need.Shelf.wanted.holds(need.status) {
            Button { pit.floor.extras.want(need, pit.floor) } label: {
                words("Me too", .ink, .card)
                    .overlay { words("Me too", .onInk, .on).mask { Filling(amount: need.mine ? 1 : 0) } }
                    .animation(.easeOut(duration: 0.3), value: need.mine)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .sensoryFeedback(.selection, trigger: need.mine)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(need.votes == 0 ? "Me too" : "Me too \(need.votes)")
            .accessibilityAddTraits(need.mine ? [.isButton, .isSelected] : .isButton)
        } else {
            words("wanted it", .ink, .card).accessibilityElement(children: .ignore).accessibilityLabel("\(need.votes) wanted it").accessibilityAddTraits(.isStaticText)
        }
    }

    private func words(_ label: String, _ ink: Color, _ paper: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(need.votes)").font(.pitButton(24)).tracking(-0.5).monospacedDigit().contentTransition(.numericText())
            Text(label).font(.pitButton(13))
        }
        .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 6)
        .frame(width: 76).frame(maxHeight: .infinity)
        .foregroundStyle(ink).background(paper)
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

/// The same vote, as the page's one big button.
private struct WantButton: View {
    let need: Need
    @Environment(Pit.self) private var pit

    var body: some View {
        if Need.Shelf.wanted.holds(need.status) {
            FillButton(label: need.votes == 0 ? "Me too" : "Me too \(need.votes)", on: need.mine, ink: .panelInk, paper: .panel, size: 21, height: 58, wide: true) { pit.floor.extras.want(need, pit.floor) }
        } else {
            Text("\(need.votes) wanted it").font(.pitButton(17)).frame(minHeight: 44)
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
                    NeedCard(need: need).padding(.vertical, 12)
                } else {
                    Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 40).padding(.leading, 24).padding(.trailing, 20).padding(.top, 16)
                }
            }
            .background(Color.ground)
            .modifier(Settles())
            FloorTray {
                if let need {
                    WantButton(need: need)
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

import SwiftUI

/// Community Needs: what traders asked the app to do, and what became of it.
struct NeedsPage: View {
    @Environment(Pit.self) private var pit
    @Namespace private var line

    var body: some View {
        let extras = pit.floor.extras, needs = extras.needs?.filter { extras.shelf.holds($0.status) }
        VStack(spacing: 0) {
            TopBar(left: "Community Needs") { Button("Done") { pit.show(.review); pit.page = .settings; pit.floor.path = [] }.buttonStyle(Reach(.trailing)) }.modifier(Settles(by: 0))
            HStack(spacing: 20) {
                ForEach(Need.Shelf.allCases, id: \.self) { shelf in
                    let here = extras.shelf == shelf
                    Button { withAnimation(.settle) { extras.shelf = shelf } } label: {
                        Text(shelf.rawValue).font(here ? .pitBold(30) : .custom(PitFont.regular, fixedSize: 30)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.7)
                            .overlay(alignment: .bottom) { if here { Rectangle().frame(height: 3).matchedGeometryEffect(id: "line", in: line) } }
                            .frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed()).accessibilityAddTraits(here ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24).padding(.bottom, 6).modifier(Settles(by: 0))
            ScrollView {
                if needs?.isEmpty == true {
                    Words(empty(extras.shelf), size: 60).padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
                }
                LazyVStack(spacing: 0) { ForEach(needs ?? []) { NeedRow(need: $0) } }.id(extras.shelf).transition(.opacity)
            }
            .refreshable { await load() }
            .modifier(Settles())
            FloorTray {
                Shout(label: "Ask for something", size: 40) { pit.floor.open(.askNeed) }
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

private struct NeedRow: View {
    let need: Need
    @Environment(Pit.self) private var pit

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { pit.floor.open(.need(need.id)) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Words([.mine(need.title)], size: 31)
                    Text(need.by == pit.floor.me?.id ? "I asked for this" : "\(need.name.isEmpty ? "Someone" : need.name) asked for this").font(.pitLabel(15)).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressed()).accessibilityHint("Opens it")
            HStack {
                StatusWord(status: need.status)
                Spacer()
                WantButton(need: need)
            }
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 14).padding(.bottom, 12)
        .overlay(alignment: .top) { Rule() }
    }
}

/// Where it stands. A small square fills up as it gets closer.
private struct StatusWord: View {
    let status: Need.Status
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(.clear).frame(width: 16, height: 16)
                .overlay { Filling(amount: amount).fill(Color.mark) }
                .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 2) }
                .accessibilityHidden(true)
            Text(status.label.prefix(1).uppercased() + status.label.dropFirst()).font(.pitButton(17))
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
            Text(need.votes == 1 ? "1 wanted it" : "\(need.votes) wanted it").font(.pitButton(17)).frame(minHeight: 44)
        } else if big {
            FillButton(label: label, on: need.mine, ink: .panelInk, paper: .panel, size: 21, height: 58, wide: true) { pit.floor.extras.want(need, pit.floor) }
        } else {
            FillButton(label: label, on: need.mine) { pit.floor.extras.want(need, pit.floor) }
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
            TopBar(left: "") { Button("Done", action: leave).buttonStyle(Reach(.trailing)) }.modifier(Settles(by: 0))
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let need {
                        Button { pit.floor.open(.person(need.by)) } label: { Byline(name: need.name, at: need.at) }.buttonStyle(Pressed())
                        Words([.mine(need.title)], size: need.title.count > 50 ? 42 : 56)
                        if !need.details.isEmpty { Written(text: need.details, size: 25) }
                        StatusWord(status: need.status)
                    } else {
                        Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 60)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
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
                SayPage(left: "Ask for something", lead: "It would help me because", prompt: "my New York trades look worse", text: $details, limit: 300, back: { second = false }, cancel: leave) {
                    Main(label: working ? "Asking" : details.trimmed.isEmpty ? "Ask without a reason" : "Ask for it", action: ask).disabled(working).padding(.bottom, 12)
                }
            } else {
                SayPage(left: "Ask for something", lead: "I need", prompt: "to filter my log by session", text: $title, limit: Need.longestTitle, cancel: leave) {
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
            if await pit.floor.attempt({ _ = try await home.ask(title.trimmed, because: details.trimmed); try await pit.floor.extras.loadNeeds() }) {
                pit.floor.extras.shelf = .wanted
                leave()
            }
            working = false
        }
    }
}

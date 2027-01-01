import SwiftUI

/// The Floor: the feed and the chats, with pages that open on top so the trader's place in the feed is kept.
struct FloorView: View {
    /// Opens on the chats, for a tab of their own.
    var chats = false
    @Environment(Pit.self) private var pit
    @State private var signingIn = false

    var body: some View {
        let floor = pit.floor
        Group {
            if floor.home?.isOpen != true {
                if signingIn { SignInView(to: chats ? "Chats" : "Floor") { signingIn = false } } else { Door { signingIn = true } }
            } else if let me = floor.me {
                if me.signed < Floor.rules { RulesPage() } else { pages }
            } else {
                Waiting()
            }
        }
        .overlay(alignment: .top) { Trouble() }
        .task(id: floor.home?.isOpen) { await floor.enter() }
        .onAppear { floor.onChats = chats }
    }

    private var pages: some View {
        let path = pit.floor.path
        return ZStack {
            GeometryReader { screen in Group { if chats { ChatsPage() } else { FeedPage() } }.fitted(to: screen.size) }.accessibilityHidden(!path.isEmpty).allowsHitTesting(path.isEmpty)
            ForEach(path) { stop in
                let top = stop.id == path.last?.id
                Arriving(stop: stop) {
                    GeometryReader { screen in page(stop.page).fitted(to: screen.size) }
                }
                .accessibilityHidden(!top)
                .allowsHitTesting(top)
            }
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }

    @ViewBuilder private func page(_ page: FloorPage) -> some View {
        switch page {
        case .item(let ref): ItemPage(ref: ref)
        case .callOut(let trade, let name): CallOutPage(trade: trade, name: name)
        case .person(let id): PersonPage(id: id)
        case .people: PeoplePage()
        case .blocked: BlockedPage()
        case .me: MePage()
        case .seen: if let me = pit.floor.me { PersonPage(id: me.id) }
        case .chat(let id): ChatView(id: id)
        case .newChat: NewChatPage()
        case .write: WritePage()
        case .share(let id): SharePage(id: id)
        case .report(let what): ReportPage(what: what)
        case .communityNeeds: CommunityNeedsPage()
        case .featureRequest(let id): FeatureRequestPage(id: id)
        case .askForFeature: AskForFeaturePage()
        case .resourceLinks(let id, let name): ResourceLinksPage(person: id, name: name)
        case .addResourceLink: AddResourceLinkPage()
        }
    }
}

/// Something didn't work. It comes down from the top, says so, and goes.
struct Trouble: View {
    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let problem = pit.floor.problem
        ZStack {
            if let problem {
                Button { pit.floor.problem = nil } label: {
                    Text(problem).font(.pitButton(18)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).padding(.vertical, 14)
                        .foregroundStyle(Color.panelInk)
                        .background(Color.panel.ignoresSafeArea(edges: .top))
                        .overlay(alignment: .bottom) { Color.paper.frame(height: 1.5) }
                }
                .buttonStyle(Pressed())
                .transition(still ? .opacity : .move(edge: .top))
                .task(id: problem) {
                    AccessibilityNotification.Announcement(problem).post()
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { pit.floor.problem = nil }
                }
            }
        }
        .animation(.settle, value: problem)
    }
}

/// Before signing in.
private struct Door: View {
    let signIn: () -> Void
    var body: some View {
        Screen {
            TopBar(left: "Floor") { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Words([.app("The Floor is where traders"), .mine("say what really happened.")], size: 60)
                    Words([.app("Shared trades, replies, and chats with people I follow. It needs my \(Bundle.main.appName) account, the same one as the website.")], size: 25)
                    Words([.app("Signing in also keeps a copy of my journal in that account."), .mine("Nobody on the Floor sees a trade until I share it.")], size: 25)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            Main(label: "Sign in", action: signIn).padding(.bottom, 8)
            Rule(faint: true)
        }
    }
}

private struct Waiting: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        Screen {
            TopBar(left: "Floor") { EmptyView() }
        } content: {
            if pit.floor.away {
                Words([.app("I can’t reach"), .mine("the Floor"), .app("right now.")], size: 60).padding(.leading, 24).padding(.trailing, 20)
            }
        } panel: {
            if pit.floor.away {
                Main(label: "Try again") { Task { await pit.floor.enter() } }.padding(.bottom, 8)
                Rule(faint: true)
            }
        }
    }
}

/// Signed once, the same way as the morning check-in.
private struct RulesPage: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        HoldPage(left: "The Floor", phrases: [
            .app("On the Floor I talk about"), .mine("the trade, not the trader."), .app("No threats, no hate, no harassment, nothing sexual, no selling."),
            .app("If I do it anyway,"), .mine("it comes down and I’m out."),
        ], label: "Hold to sign", cancel: { pit.show(.today) }) { Task { await pit.floor.sign() } }
    }
}

// MARK: The feed

private struct FeedPage: View {
    @Environment(Pit.self) private var pit
    @Namespace private var line
    /// Reading, further down: the words and the panel behind "Say something" go, so there is more room to read.
    @State private var folded = false

    var body: some View {
        let floor = pit.floor, chats = floor.scope == .chats
        VStack(spacing: 0) {
            TitleBar(title: "Floor", note: floor.home?.isPretend == true ? "Made-up people" : nil) {
                Button { floor.open(.people) } label: { Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(Pressed()).accessibilityLabel("Find someone")
                MyPhoto()
            }
            scopes
            Hair()
            // The feed goes on behind the panel and never changes its own size, so no post moves when the panel does.
            ZStack(alignment: .bottom) {
                ZStack {
                    switch floor.scope {
                    case .chats: ChatList()
                    case let scope: Feed(scope: scope, folded: $folded).id(scope)
                    }
                }
                .frame(maxHeight: .infinity)
                FloorTray(snug: folded, room: 6) {
                    FoldingAction(label: chats ? "New chat" : "Say something", folded: folded) { floor.open(chats ? .newChat : .write) }
                    Color.panelLine.frame(height: 1).opacity(folded ? 0 : 1)
                }
            }
        }
        .onChange(of: floor.scope) { withAnimation(.settle) { folded = false } }
        .task(id: floor.scope) { await floor.load(floor.scope) }
    }

    private var scopes: some View {
        let floor = pit.floor
        return HStack(spacing: 22) {
            ForEach(Floor.Scope.shown, id: \.self) { scope in
                let here = floor.scope == scope
                Button { withAnimation(.settle) { floor.scope = scope } } label: {
                    Text(scope.rawValue).font(here ? .pitBold(21) : .custom(PitFont.regular, fixedSize: 21)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
                        .overlay(alignment: .bottom) { if here { Color.mark.frame(height: 3).offset(y: 3).matchedGeometryEffect(id: "line", in: line) } }
                        .overlay(alignment: .topTrailing) {
                            if scope == .chats, !here, floor.hasNewChats { Color.mark.frame(width: 8, height: 8).offset(x: 10, y: 3).accessibilityHidden(true) }
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .foregroundStyle(here ? Color.ink : Color.soft)
                .buttonStyle(Pressed())
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.bottom, 4)
    }
}

/// The chats as a page of their own.
private struct ChatsPage: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            TitleBar(title: "Chats", note: floor.home?.isPretend == true ? "Made-up people" : nil) { MyPhoto() }
            Hair()
            ZStack(alignment: .bottom) {
                ChatList().frame(maxHeight: .infinity)
                FloorTray(room: 6) {
                    FoldingAction(label: "New chat", folded: false) { floor.open(.newChat) }
                    Color.panelLine.frame(height: 1)
                }
            }
        }
        .task { await floor.load(.chats) }
    }
}

/// Opens my page.
private struct MyPhoto: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        let me = pit.floor.me
        Button { pit.floor.open(.me) } label: { Photo(name: me?.name ?? "", address: me?.photo, size: 36).frame(width: 44, height: 44, alignment: .trailing).contentShape(Rectangle()) }
            .buttonStyle(Pressed()).accessibilityLabel("My page")
    }
}

/// The shared bottom action, drawn so that it can fold: the words and the panel go, and the square stays exactly where it is.
private struct FoldingAction: View {
    let label: String
    let folded: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                Text(label).font(.pitBold(27)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .opacity(folded ? 0 : 1).allowsHitTesting(!folded)
            .animation(.easeOut(duration: folded ? 0.12 : 0.25), value: folded)
            // The square says the same, and it is always there.
            .accessibilityHidden(true)
            Button(action: action) {
                Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.buttonInk)
                    .frame(width: 36, height: 36).background(Color.button)
                    // Keeps it apart from a dark picture or a filled button that scrolls under it.
                    .padding(3).background(Color.ground.opacity(folded ? 1 : 0)).padding(-3)
                    .frame(width: 56, height: 56, alignment: .trailing).contentShape(Rectangle())
            }
            .buttonStyle(Pressed()).accessibilityLabel(label).accessibilityIdentifier(folded ? "folded" : "unfolded")
        }
    }
}

private struct Feed: View {
    let scope: Floor.Scope
    @Binding var folded: Bool
    @Environment(Pit.self) private var pit
    /// Where the feed was when it last turned around. Kept aside, so scrolling doesn't draw the feed again.
    private final class Place { var turned: CGFloat = 0, last: CGFloat = 0 }
    @State private var place = Place()

    /// Folds after a real scroll down, unfolds after one back up. A finger that only wavers changes nothing.
    private func scrolled(to y: CGFloat) {
        // Pulled past the top, or back at it.
        if y < 24 { place.turned = y; place.last = y; if folded { withAnimation(.settle) { folded = false } }; return }
        if (y > place.last) != (place.last > place.turned), y != place.last { place.turned = place.last }
        place.last = y
        let way = y - place.turned
        if way > 40, !folded { withAnimation(.settle) { folded = true } }
        if way < -60, folded { withAnimation(.settle) { folded = false } }
    }

    var body: some View {
        let floor = pit.floor, refs = floor.lists[scope]
        ScrollView {
            if let refs, refs.isEmpty {
                if scope == .following { NobodyYet() } else {
                    Words([.app("It’s quiet."), .mine("Go first.")], size: 40).padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
                }
            }
            LazyVStack(spacing: 12) {
                ForEach(refs ?? [], id: \.self) { ref in
                    if let item = floor.items[ref] {
                        FloorRow(item: item)
                            .onAppear { if ref == refs?.last { Task { await floor.load(scope, more: true) } } }
                    }
                }
            }
            .padding(.top, 12)
            .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .named("feed")).minY } action: { scrolled(to: $0) }
        }
        .coordinateSpace(.named("feed"))
        .contentMargins(.bottom, 130, for: .scrollContent)
        .background(Color.ground)
        .refreshable { await floor.load(scope) }
        .transition(.opacity)
    }
}

/// Following, before there is anything in it: a few people to start with, right here.
private struct NobodyYet: View {
    @Environment(Pit.self) private var pit
    @State private var people: [FloorPerson]?
    /// This trader follows people already, and they haven't said anything.
    @State private var some = false

    var body: some View {
        let floor = pit.floor
        VStack(alignment: .leading, spacing: 0) {
            if let people {
                VStack(alignment: .leading, spacing: 14) {
                    Words(some ? [.app("Nobody I follow has"), .mine("said anything"), .app("yet.")] : [.app("I don’t follow"), .mine("anyone"), .app("yet.")], size: 40)
                    if people.contains(where: \.following) { FillButton(label: "See what they’ve said", on: false) { Task { await look() } }.transition(.opacity) }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10).padding(.bottom, 20)
                PeopleBlock(people: people) { person in
                    FillButton(label: person.following ? "Following" : "Follow", on: person.following, paper: .card, size: 16) { withAnimation(.settle) { floor.follow(person, in: $people) } }
                }
            }
        }
        .task {
            guard people == nil, let home = floor.home else { return }
            await floor.attempt {
                let all = try await home.people("", .all)
                some = all.contains(where: \.following)
                withAnimation(.settle) { people = Array(all.filter { !$0.following }.prefix(6)) }
            }
        }
    }

    /// With something to read, the feed takes this page's place. Without, it says so, and the others are still here to follow.
    private func look() async {
        await pit.floor.load(.following)
        guard pit.floor.lists[.following]?.isEmpty == true else { return }
        withAnimation(.settle) { some = true; people?.removeAll(where: \.following) }
    }
}

/// What someone typed, with their own line breaks.
struct Written: View {
    let text: String
    var size: CGFloat = 23
    var bold = false
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.35) {
            ForEach(Array(text.split(whereSeparator: \.isNewline).enumerated()), id: \.offset) { _, line in Words([bold ? .mine(String(line)) : .app(String(line))], size: size) }
        }
    }
}

extension Date {
    /// "9:42 AM" today, "Wed" this week, "Dec 28" before that.
    var onTheFloor: String {
        let now = Clock.now
        if Calendar.current.isDate(self, inSameDayAs: now) { return formatted(date: .omitted, time: .shortened) }
        if now.timeIntervalSince(self) < 6 * 86_400 { return formatted(.dateTime.weekday(.abbreviated)) }
        return formatted(.dateTime.month(.abbreviated).day())
    }
}

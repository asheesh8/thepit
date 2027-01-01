import SwiftUI

/// The Floor: the feed and the chats, with pages that open on top so the trader's place in the feed is kept.
struct FloorView: View {
    @Environment(Pit.self) private var pit
    @State private var signingIn = false

    var body: some View {
        let floor = pit.floor
        Group {
            if floor.home?.isOpen != true {
                if signingIn { SignInView { signingIn = false } } else { Door { signingIn = true } }
            } else if let me = floor.me {
                if me.signed < Floor.rules { RulesPage() } else { pages }
            } else {
                Waiting()
            }
        }
        .overlay(alignment: .top) { Trouble() }
        .task(id: floor.home?.isOpen) { await floor.enter() }
    }

    private var pages: some View {
        let path = pit.floor.path
        return ZStack {
            GeometryReader { screen in FeedPage().fitted(to: screen.size) }.accessibilityHidden(!path.isEmpty).allowsHitTesting(path.isEmpty)
            ForEach(path) { stop in
                let top = stop.id == path.last?.id
                Arriving(stop: stop) {
                    GeometryReader { screen in page(stop.page).fitted(to: screen.size) }
                }
                .accessibilityHidden(!top)
                .allowsHitTesting(top)
            }
        }
        .foregroundStyle(Color.pit)
        .background(Color.white.ignoresSafeArea())
    }

    @ViewBuilder private func page(_ page: FloorPage) -> some View {
        switch page {
        case .item(let ref): ItemPage(ref: ref)
        case .callOut(let trade, let name): CallOutPage(trade: trade, name: name)
        case .person(let id): PersonPage(id: id)
        case .people: PeoplePage()
        case .blocked: BlockedPage()
        case .me: MePage()
        case .chat(let id): ChatView(id: id)
        case .newChat: NewChatPage()
        case .notes(let id): SharedNotesPage(id: id)
        case .write: WritePage()
        case .share(let id): SharePage(id: id)
        case .report(let what): ReportPage(what: what)
        }
    }
}

/// Something didn't work. It comes down from the top, says so, and goes.
private struct Trouble: View {
    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let problem = pit.floor.problem
        ZStack {
            if let problem {
                Button { pit.floor.problem = nil } label: {
                    Text(problem).font(.pitButton(18)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).padding(.vertical, 14)
                        .foregroundStyle(.white)
                        .background(Color.pit.ignoresSafeArea(edges: .top))
                        .overlay(alignment: .bottom) { Color.white.frame(height: 1.5) }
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

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            HStack {
                Button(floor.home?.isPretend == true ? "Made-up people" : floor.me?.name ?? "Me") { floor.open(.me) }
                    .lineLimit(1).frame(minWidth: 44, minHeight: 44, alignment: .leading).accessibilityLabel("My page")
                Spacer()
                Button("Find someone") { floor.open(.people) }.frame(minHeight: 44)
            }
            .font(.pitLabel(15)).padding(.horizontal, 24)
            scopes
            ZStack {
                switch floor.scope {
                case .chats: ChatList()
                case let scope: Feed(scope: scope).id(scope)
                }
            }
            .frame(maxHeight: .infinity)
            FloorTray {
                Shout(label: floor.scope == .chats ? "New chat" : "Say something", size: 40) { floor.open(floor.scope == .chats ? .newChat : .write) }
                Rule(faint: true)
            }
        }
        .task(id: floor.scope) { await floor.load(floor.scope) }
    }

    private var scopes: some View {
        let floor = pit.floor
        return HStack(spacing: 20) {
            ForEach(Floor.Scope.allCases, id: \.self) { scope in
                let here = floor.scope == scope
                Button { withAnimation(.settle) { floor.scope = scope } } label: {
                    Text(scope.rawValue).font(here ? .pitBold(30) : .custom(PitFont.regular, fixedSize: 30)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.7)
                        .overlay(alignment: .bottom) { if here { Rectangle().frame(height: 3).matchedGeometryEffect(id: "line", in: line) } }
                        .overlay(alignment: .topTrailing) {
                            if scope == .chats, !here, floor.chats?.contains(where: floor.isNew) == true { Rectangle().frame(width: 8, height: 8).offset(x: 10, y: 6).accessibilityHidden(true) }
                        }
                        .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.bottom, 6)
    }
}

private struct Feed: View {
    let scope: Floor.Scope
    @Environment(Pit.self) private var pit

    var body: some View {
        let floor = pit.floor, refs = floor.lists[scope]
        ScrollView {
            if let refs, refs.isEmpty {
                VStack(alignment: .leading, spacing: 20) {
                    Words(scope == .following ? [.app("Nobody I follow has"), .mine("said anything"), .app("yet.")] : [.app("It’s quiet."), .mine("Go first.")], size: 60)
                    if scope == .following { FillButton(label: "Find someone to follow", on: false) { floor.open(.people) } }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
            }
            LazyVStack(spacing: 0) {
                ForEach(refs ?? [], id: \.self) { ref in
                    if let item = floor.items[ref] {
                        FloorRow(item: item)
                            .onAppear { if ref == refs?.last { Task { await floor.load(scope, more: true) } } }
                    }
                }
            }
        }
        .refreshable { await floor.load(scope) }
        .transition(.opacity)
    }
}

/// A trade or a post. Red when the trade wasn't in the plan.
struct FloorRow: View {
    let item: FloorItem
    /// In the feed a tap opens it. On its own page it is already open.
    var opens = true
    @Environment(Pit.self) private var pit
    @State private var top: CGFloat = 0

    private var ink: Color { item.inPlan == false ? .white : .pit }
    private var paper: Color { item.inPlan == false ? .pit : .white }
    private var key: AnyHashable { AnyHashable(item.ref) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { pit.floor.open(.person(item.by)) } label: { Byline(name: item.name, photo: item.photo, at: item.at, ink: ink, paper: paper) }
                .buttonStyle(Pressed())
            if opens {
                Button { pit.floor.open(.item(item.ref), lifting: key, from: top) } label: { said.contentShape(Rectangle()) }.buttonStyle(Pressed())
                    .accessibilityHint("Opens it")
            } else {
                said
            }
            HStack {
                Text(item.replies == 0 ? "No replies yet" : item.replies == 1 ? "1 reply" : "\(item.replies) replies").font(.pitButton(17)).contentTransition(.numericText())
                Spacer()
                FillButton(label: item.props == 0 ? "Props" : "Props \(item.props)", on: item.mine, ink: ink, paper: paper) { pit.floor.props(item.ref) }
            }
            .padding(.top, 8)
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 4).padding(.bottom, 12)
        .foregroundStyle(ink)
        .background(paper)
        .overlay(alignment: .top) { ink.frame(height: 1.5) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
        .opacity(opens && pit.floor.isLifted(key) ? 0 : 1)
    }

    private var said: some View {
        VStack(alignment: .leading, spacing: 10) {
            if item.kind == .trade {
                Words(item.sentence, size: 38)
                if !item.body.isEmpty { Written(text: item.body) }
                if let next = item.next, !next.isEmpty { Words([.app("Next time:"), .mine(next)], size: 23) }
            } else if !item.body.isEmpty {
                Written(text: item.body, size: item.body.count <= 36 ? 56 : item.body.count <= 90 ? 40 : item.body.count <= 200 ? 30 : 24, bold: item.body.count <= 200)
            }
            if let chart = item.chart {
                AsyncImage(url: chart) { $0.resizable().scaledToFit() } placeholder: { ink.opacity(0.12).frame(height: 200) }
                    .frame(maxWidth: .infinity).accessibilityLabel("A picture \(item.name) added")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

struct Byline: View {
    let name: String
    var photo: String?
    let at: Date
    var ink = Color.pit, paper = Color.white
    var body: some View {
        HStack(spacing: 8) {
            Photo(address: photo, size: 26, ink: ink, paper: paper)
            Text(name).font(.pitButton(16)).lineLimit(1)
            Spacer()
            Text(at.onTheFloor).font(.pitLabel(15))
        }
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Someone's picture, printed in the page's one color. Nothing when they don't have one.
struct Photo: View {
    let address: String?
    let size: CGFloat
    var ink = Color.pit, paper = Color.white

    var body: some View {
        if let url = Pictures.url(address) {
            ZStack {
                paper
                AsyncImage(url: url) { image in
                    // White where the picture is light, red where it is dark.
                    ZStack { Color.pit; image.resizable().scaledToFill().grayscale(1).contrast(1.15).blendMode(.screen) }.compositingGroup()
                } placeholder: { ink.opacity(0.15) }
            }
            .frame(width: size, height: size).clipped().accessibilityHidden(true)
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

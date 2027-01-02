import SwiftUI

/// The Floor's pages that are open now, each on top of the one before.
struct FloorStops: View {
    let path: [Floor.Stop]
    @Environment(Pit.self) private var pit

    var body: some View {
        ForEach(path) { stop in
            let isOnTop = stop.id == path.last?.id
            Arriving(stop: stop) {
                GeometryReader { screen in page(stop.page).fitted(to: screen.size) }
            }
            .accessibilityHidden(!isOnTop)
            .allowsHitTesting(isOnTop)
        }
    }

    @ViewBuilder private func page(_ page: FloorPage) -> some View {
        switch page {
        case .item(let ref): ItemPage(ref: ref)
        case .callOut(let trade, let name): CallOutPage(trade: trade, name: name)
        case .person(let id): PersonPage(id: id)
        case .people: PeoplePage()
        case .me: MyPage()
        case .editMe: EditMyPage()
        case .myPosts: MyPostsPage()
        case .seen: if let me = pit.floor.me { PersonPage(id: me.id) }
        case .chat(let id): ChatView(id: id)
        case .newChat: NewChatPage()
        case .notes(let id): SharedNotesPage(id: id)
        case .write: WritePage()
        case .share(let id): SharePage(id: id)
        case .report(let what): ReportPage(what: what)
        case .communityNeeds: CommunityNeedsPage()
        case .featureRequest(let id): FeatureRequestPage(id: id)
        case .askForFeature: AskForFeaturePage()
        case .resourceLinks(let id, let name): ResourceLinksPage(person: id, name: name)
        case .addResourceLink: AddResourceLinkPage()
        case .strategies(let id, let name): PersonStrategiesPage(person: id, name: name)
        }
    }
}

/// A tab with the Floor's pages over it, so that my page opens from any tab and goes back to that one.
struct TabUnderFloorPages<Content: View>: View {
    @ViewBuilder var tab: Content
    @Environment(Pit.self) private var pit

    /// The Floor and Chats show their own pages once I'm signed in. Signed out, my page is the only one there is.
    private var path: [Floor.Stop] {
        let floor = pit.floor
        guard floor.service?.isOpen == true else { return floor.path.filter { $0.page == .me } }
        return pit.tab == .floor || pit.tab == .chats ? [] : floor.path
    }

    /// Everything past my own page is the Floor, which asks for its rules to be signed first.
    private var needsRules: Bool {
        guard let me = pit.floor.me else { return false }
        return me.signed < Floor.rules && path.last.map { $0.page != .me } == true
    }

    var body: some View {
        ZStack {
            tab
                .accessibilityHidden(!path.isEmpty)
                .allowsHitTesting(path.isEmpty)
            if needsRules { RulesPage() } else { FloorStops(path: path) }
        }
        .foregroundStyle(Color.ink)
        .overlay(alignment: .top) { if !path.isEmpty { Trouble() } }
    }
}

import SwiftUI

enum FloorPage: Hashable {
    case item(FloorItem.Ref)
    case callOut(trade: UUID, name: String)
    case person(UUID)
    case people, me, editMe, myPosts
    /// My own page, the way other people see it.
    case seen
    case chat(UUID)
    case newChat
    case notes(UUID)
    case write
    case share(UUID)
    case report(Reported)
    case communityNeeds
    case featureRequest(UUID)
    case askForFeature
    case resourceLinks(of: UUID, name: String)
    case addResourceLink
    case strategies(of: UUID, name: String)
}

/// What the Floor shows, and where on it the trader is.
@MainActor @Observable
final class Floor {
    /// The rules a trader signs once. Raise the number when the words change, and everyone signs again.
    nonisolated static let rules = 1

    /// Whose posts the feed shows.
    enum Scope: String, CaseIterable {
        case everyone = "Everyone"
        case following = "Following"
    }

    /// One page on top of the feed.
    struct Stop: Identifiable, Equatable {
        let id = UUID()
        let page: FloorPage
        /// What was tapped, and where on the screen it was, so the page can start from there.
        var lifted: AnyHashable?
        var from: CGPoint?
        /// Where the panel began on the page before.
        var panel: CGFloat?
        init(_ page: FloorPage, lifted: AnyHashable? = nil, from: CGPoint? = nil, panel: CGFloat? = nil) {
            self.page = page
            self.lifted = lifted
            self.from = from
            self.panel = panel
        }
    }

    let service: FloorService?
    let communityNeeds: CommunityNeeds
    /// Whys and links on people's pages.
    let profileDetails: ProfileDetailsStore
    var path: [Stop] = []
    var scope = Scope.everyone
    private(set) var me: FloorMe?
    /// Every trade and post seen so far, so giving props in one place shows everywhere.
    private(set) var items: [FloorItem.Ref: FloorItem] = [:]
    private(set) var lists: [Scope: [FloorItem.Ref]] = [:]
    private(set) var finished: Set<Scope> = []
    private(set) var chats: [FloorChat]?
    private(set) var read: [String: Double]
    /// Something the trader tried that didn't work, in words.
    var problem: String?
    /// The Floor couldn't be reached when it was opened.
    private(set) var away = false
    /// Where the panel starts on the page now showing. Zero when that isn't known.
    @ObservationIgnored var panel: CGFloat = 0
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var loading: Set<Scope> = []
    @ObservationIgnored private var isLoadingChats = false

    init(service: FloorService?, defaults: UserDefaults = .standard) {
        self.service = service
        communityNeeds = CommunityNeeds(service: service?.communityNeeds)
        profileDetails = ProfileDetailsStore(service: service?.profileDetails)
        self.defaults = defaults
        read = defaults.dictionary(forKey: "floor.read") as? [String: Double] ?? [:]
    }

    // MARK: Getting around

    func open(_ page: FloorPage, lifting: AnyHashable? = nil, from: CGPoint? = nil) {
        // This trader's own page is always the one they can change.
        let next: FloorPage = page == me.map { FloorPage.person($0.id) } ? .me : page
        guard path.last?.page != next else { return }
        path.append(Stop(next, lifted: lifting, from: from, panel: panel == 0 ? nil : panel))
    }

    func isLifted(_ key: AnyHashable) -> Bool { path.contains { $0.lifted == key } }

    /// What the page under this one is called, for the way back to it.
    func under(_ stop: Stop?) -> String {
        let here = path.firstIndex { $0.id == stop?.id } ?? path.count
        guard here > 0 else { return tabName }
        switch path[here - 1].page {
        case .item(let ref): return ref.kind == .trade ? "Trade" : "Post"
        case .person(let id): return names[id] ?? "Their page"
        case .people: return "Find someone"
        case .me, .seen: return "My page"
        case .editMe: return "Edit my page"
        case .myPosts: return "My posts"
        case .chat(let id): return chats?.first { $0.id == id }?.name ?? "Chat"
        case .communityNeeds: return "Community Needs"
        case .featureRequest: return "This request"
        case .resourceLinks(let id, let name): return id == me?.id ? "What shaped me" : "What shaped \(name)"
        case .notes: return "Notes we share"
        case .strategies: return "Strategies"
        case .callOut, .newChat, .write, .share, .report, .askForFeature, .addResourceLink: return tabName
        }
    }
    /// What the tab under the first page is called. My page opens from every tab.
    var tabName = "Floor"
    /// People whose pages were opened.
    private(set) var names: [UUID: String] = [:]
    func met(_ person: FloorPerson) { names[person.id] = person.name }

    // MARK: Loading

    /// Runs something that talks to the server. Says what went wrong and returns false when it didn't work.
    @discardableResult
    func attempt(_ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            return true
        } catch is CancellationError { return false } catch {
            problem = Self.words(for: error)
            return false
        }
    }

    static func words(for error: Error) -> String {
        switch FloorProblem(error) {
        case .noConnection: "No connection. Nothing was sent."
        case .notAllowed: "That isn’t allowed any more."
        case .notThere: "That isn’t there any more."
        case .alreadyTaken: "Someone already has that name."
        case .wordNotAllowed: "There’s a word in that we don’t allow here."
        case .bannedFromPosting: "You can’t post on the Floor any more."
        case .tooMany: "That’s as many as fit. Take one down first."
        case .tooFast: "That was a lot at once. Wait a minute, then try again."
        case .unexpected: "Something went wrong on our side. Try again later."
        }
    }

    /// Someone else may have signed in since.
    func enter() async {
        guard let service, service.isOpen else {
            if me != nil { forget() }
            return
        }
        do {
            let new = try await service.me()
            if let me, me.id != new.id { forget() }
            me = new
            away = false
        } catch is CancellationError {} catch { away = me == nil }
    }

    private func forget() {
        me = nil
        items = [:]
        lists = [:]
        finished = []
        chats = nil
        away = false
        // My page is there without an account too.
        path.removeAll { $0.page != .me }
        communityNeeds.forget()
        profileDetails.forget()
    }

    func sign() async {
        guard let service else { return }
        if await attempt({ try await service.sign(version: Self.rules) }) { me?.signed = Self.rules }
    }

    func save(_ new: FloorMe) async -> Bool {
        guard let service else { return false }
        guard await attempt({ try await service.save(new) }) else { return false }
        me = new
        return true
    }

    func save(photo: Data) async {
        guard let service else { return }
        await attempt {
            try await service.save(photo: photo)
            me = try await service.me()
        }
    }

    func load(_ scope: Scope, more: Bool = false) async {
        guard let service, !loading.contains(scope) else { return }
        loading.insert(scope)
        defer { loading.remove(scope) }
        let last = more ? lists[scope]?.last.flatMap { items[$0]?.at } : nil
        if more, last == nil || finished.contains(scope) { return }
        do {
            let new = try await service.feed(of: nil, following: scope == .following, before: last)
            keep(new)
            if new.isEmpty || new.count < 30 { finished.insert(scope) } else { finished.remove(scope) }
            let refs = new.map(\.ref)
            let old = more ? lists[scope] ?? [] : []
            lists[scope] = old + refs.filter { !old.contains($0) }
        } catch is CancellationError {} catch {
            if lists[scope] == nil { lists[scope] = [] }
            problem = Self.words(for: error)
        }
    }

    func loadChats() async {
        guard let service, !isLoadingChats else { return }
        isLoadingChats = true
        defer { isLoadingChats = false }
        do {
            chats = try await service.chats()
        } catch is CancellationError {
            // The page closed before the answer came.
        } catch {
            // An empty list stops the waiting, and the words say why it is empty.
            chats = chats ?? []
            problem = Self.words(for: error)
        }
    }

    /// Lets the Chats tab show its red mark before Chats was ever opened. Nobody asked for this, so a failure stays
    /// quiet.
    func checkForNewChats() async {
        guard let service, service.isOpen else { return }
        // Without knowing who I am, my own last message would look like a new one.
        if me == nil { await enter() }
        guard me != nil, !isLoadingChats, let latest = try? await service.chats() else { return }
        chats = latest
    }

    /// Something new of this trader's own goes in at the top, and the rest moves down for it.
    func arrive() async {
        guard let service, let new = try? await service.feed(of: nil, following: false, before: nil) else { return }
        keep(new)
        let refs = new.map(\.ref)
        let old = lists[.everyone] ?? []
        withAnimation(.settle) {
            lists[.everyone] = refs + old.filter { !refs.contains($0) && items[$0]?.by != me?.id }
        }
    }

    func keep(_ new: [FloorItem]) { for item in new { items[item.ref] = item } }

    func thread(_ ref: FloorItem.Ref) async throws -> FloorThread? {
        let thread = try await service?.thread(ref)
        if let thread { keep([thread.item]) }
        return thread
    }

    // MARK: Doing

    /// Follows or unfollows someone in a list. Shows at once, and goes back if it didn't work.
    func follow(_ person: FloorPerson, in people: Binding<[FloorPerson]?>) {
        guard let service else { return }
        func set(_ on: Bool) {
            if let i = people.wrappedValue?.firstIndex(where: { $0.id == person.id }) {
                people.wrappedValue![i].following = on
            }
        }
        set(!person.following)
        Task {
            if await !attempt({ try await service.follow(person.id, on: !person.following) }) { set(person.following) }
        }
    }

    /// Shows at once, and goes back if the server says no.
    func props(_ ref: FloorItem.Ref) {
        guard let service, let item = items[ref] else { return }
        let on = !item.mine
        set(ref, on)
        Task { if await !attempt({ try await service.props(ref, on: on) }) { set(ref, !on) } }
    }

    private func set(_ ref: FloorItem.Ref, _ on: Bool) {
        guard var item = items[ref], item.mine != on else { return }
        item.mine = on
        item.props = max(0, item.props + (on ? 1 : -1))
        items[ref] = item
    }

    /// Takes something off this trader's screen.
    func drop(_ ref: FloorItem.Ref) {
        for scope in lists.keys { lists[scope]?.removeAll { $0 == ref } }
    }

    func drop(person: UUID) {
        for scope in lists.keys { lists[scope]?.removeAll { items[$0]?.by == person } }
        chats?.removeAll { !$0.group && $0.people.first?.id == person }
    }

    func countReply(on ref: FloorItem.Ref, _ change: Int) { items[ref]?.replies += change }

    // MARK: Chats

    /// Groups this trader is in with someone.
    func groups(with person: UUID) -> [FloorChat] {
        chats?.filter { $0.group && $0.people.contains { $0.id == person } } ?? []
    }

    /// Leaves a group, or takes someone out of one this trader made.
    func part(_ chat: FloorChat, from person: UUID) async -> Bool {
        guard let service, let me else { return false }
        guard await attempt({ try await service.take(chat.mine ? person : me.id, outOf: chat.id) }) else {
            return false
        }
        withAnimation(.settle) {
            if chat.mine, let i = chats?.firstIndex(where: { $0.id == chat.id }) {
                chats![i].people.removeAll { $0.id == person }
            } else {
                chats?.removeAll { $0.id == chat.id }
            }
        }
        return true
    }

    /// Keeps the red square on the Chats tab true from the moment the app opens, whatever page is showing.
    func watchForNewChats() async {
        while !Task.isCancelled {
            await checkForNewChats()
            try? await Task.sleep(for: .seconds(60))
        }
    }

    var hasNewChats: Bool { chats?.contains(where: isNew) == true }

    func isNew(_ chat: FloorChat) -> Bool {
        guard let last = chat.last, last.by != me?.id else { return false }
        return last.at.timeIntervalSince1970 > read[chat.id.uuidString] ?? 0
    }

    func saw(_ message: FloorMessage, in chat: UUID) {
        let at = message.at.timeIntervalSince1970
        if at > read[chat.uuidString] ?? 0 {
            read[chat.uuidString] = at
            defaults.set(read, forKey: "floor.read")
        }
        if let i = chats?.firstIndex(where: { $0.id == chat }), chats![i].last.map({ $0.at < message.at }) ?? true {
            chats![i].last = message
            chats![i].at = message.at
        }
    }
}

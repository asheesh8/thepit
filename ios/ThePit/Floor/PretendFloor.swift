#if DEBUG
import Foundation

/// The Floor with made-up people, for trying the app out and for tests. Nothing leaves the phone.
@MainActor final class PretendFloor: FloorService {
    private let ledger: Ledger
    private let defaults: UserDefaults
    private var mine: FloorMe
    private var items: [FloorItem] = []
    private var said: [UUID: [FloorReply]] = [:]
    private var who: [FloorPerson] = []
    private var rooms: [FloorChat] = []
    private var lines: [UUID: [FloorMessage]] = [:]
    let communityNeeds: CommunityNeedsService
    let profileDetails: ProfileDetailsService

    var isOpen: Bool { true }
    var isPretend: Bool { true }

    init(ledger: Ledger, signed: Bool = false, alone: Bool = false, defaults: UserDefaults = .standard) {
        self.ledger = ledger
        self.defaults = defaults
        mine = FloorMe(
            id: UUID(),
            name: "me_trading",
            bio: "",
            markets: ["futures"],
            signed: signed ? Floor.rules : defaults.integer(forKey: "pretend.signed")
        )
        communityNeeds = MadeUpCommunityNeeds(me: mine.id)
        profileDetails = MadeUpProfileDetails(me: mine.id)
        let marcus = add(
            "marcus",
            "Funded. NY open only. Working on not chasing.",
            PretendPictures.marcus,
            following: !alone,
            followsMe: true,
            18,
            24
        )
        let dee = add(
            "dee_trades",
            "Sweeps and fair value gaps. Three trades a day, max.",
            PretendPictures.dee,
            following: !alone,
            followsMe: true,
            31,
            33
        )
        let kofi = add("kofi", "Combine number four.", PretendPictures.kofi, following: !alone, followsMe: true, 9, 16)
        let lena = add("lena_es", "ES only.", PretendPictures.lena, following: false, followsMe: true, 12, 13)
        _ = add("tobias", "", nil, following: false, followsMe: false, 0, 0)
        func ago(_ minutes: Double) -> Date { Clock.now.addingTimeInterval(-minutes * 60) }
        func trade(
            _ by: FloorPerson,
            _ minutes: Double,
            _ result: Int,
            _ side: String,
            _ market: String,
            _ tags: [String],
            _ note: String = "",
            props: Int = 0,
            on: Bool = false
        ) -> FloorItem {
            FloorItem(
                kind: .trade,
                id: UUID(),
                at: ago(minutes),
                by: by.id,
                name: by.name,
                photo: by.photo,
                symbol: market,
                side: side,
                result: result,
                tags: tags,
                body: note,
                props: props,
                mine: on
            )
        }
        func post(_ by: FloorPerson, _ minutes: Double, _ words: String, props: Int = 0, on: Bool = false) -> FloorItem
        {
            FloorItem(
                kind: .post,
                id: UUID(),
                at: ago(minutes),
                by: by.id,
                name: by.name,
                photo: by.photo,
                body: words,
                props: props,
                mine: on
            )
        }
        func reply(
            _ by: FloorPerson,
            _ minutes: Double,
            _ words: String,
            _ kind: FloorReply.Kind = .comment,
            _ reason: Callout? = nil,
            under: UUID? = nil
        ) -> FloorReply {
            FloorReply(
                kind: kind,
                id: UUID(),
                by: by.id,
                name: by.name,
                photo: by.photo,
                body: words,
                reason: reason?.rawValue,
                under: under,
                at: ago(minutes)
            )
        }
        items = [
            trade(
                marcus,
                25,
                -150,
                "short",
                "MNQ",
                ["unplanned", "chased"],
                "Saw it leave without me and hit market. Asia high wasn’t even swept yet.",
                props: 4
            ),
            post(dee, 37, "No trade is a trade.", props: 11, on: true),
            trade(
                kofi,
                72,
                220,
                "long",
                "MES",
                ["planned"],
                "Waited for the sweep of Asia low. Out at London high.",
                props: 6
            ),
            trade(lena, 95, -80, "long", "ES", ["planned"], "Stopped out, then it ran. Same stop tomorrow.", props: 9),
            post(
                kofi,
                1_300,
                "Passed the combine on the fourth try. What changed: I stopped trading after two losses, every single day, even the days I was sure.",
                props: 23
            ),
            trade(dee, 1_420, 340, "short", "MNQ", ["planned", "cut_early"], props: 7),
            trade(marcus, 1_500, -210, "long", "NQ", ["revenge", "oversized"], props: 2),
            post(
                lena,
                1_600,
                "Long one, because I kept asking myself what changed this month. I stopped looking at the number. I write the stop down before the open, I say it out loud, and when it’s gone I close the laptop and go outside. The first week I hated it. The second week I missed two good moves and lived. By the third I noticed I was sleeping. I’m not better at reading ES than I was in November. I’m just not there any more for the trades that used to cost me the whole week. That’s it. That’s the edge, for now.",
                props: 31
            ),
            post(lena, 2_900, "Flat and fine.", props: 5),
        ]
        items[2].picture = PretendPictures.chart
        // What this trader shared before.
        if !alone {
            let me = FloorPerson(id: mine.id, name: mine.name)
            items += [
                trade(me, 4_400, 180, "long", "MES", ["planned"], "Waited for the London high to go first.", props: 3),
                trade(me, 5_900, -120, "short", "MNQ", ["unplanned", "boredom"]),
                trade(me, 7_300, 260, "long", "MNQ", ["planned"], props: 5),
            ]
        }
        let callout = reply(dee, 23, "The level was right there. Wait for it.", .callout, .emotional)
        said[items[0].id] = [
            callout, reply(marcus, 21, "Yeah. I know.", .calloutReply, under: callout.id),
            reply(kofi, 16, "Did the same thing Tuesday. Walk away for a bit."),
        ]
        said[items[1].id] = [reply(marcus, 30, "Needed this one today.", .postComment)]
        said[items[3].id] = [reply(dee, 90, "", .callout, .goodLoss)]
        for i in items.indices { items[i].replies = said[items[i].id]?.filter { $0.under == nil }.count ?? 0 }
        func line(_ by: UUID, _ name: String, _ minutes: Double, _ words: String) -> FloorMessage {
            FloorMessage(id: UUID(), by: by, name: name, body: words, at: ago(minutes))
        }
        room(
            [marcus],
            nil,
            [
                line(marcus.id, marcus.name, 31, "you still watching Asia high?"),
                line(mine.id, mine.name, 29, "Yes. Not touching it till it sweeps."),
                line(marcus.id, marcus.name, 28, "ok I’m holding you to that"),
            ]
        )
        room(
            [marcus, dee, kofi],
            "NY open crew",
            [line(dee.id, dee.name, 48, "morning"), line(kofi.id, kofi.name, 41, "flat till 9:45 for me")]
        )
        room(
            [dee],
            nil,
            [line(dee.id, dee.name, 2_900, "you said two trades"), line(mine.id, mine.name, 2_890, "that one’s on me")]
        )
    }

    private func add(
        _ name: String,
        _ bio: String,
        _ photo: String?,
        following: Bool,
        followsMe: Bool,
        _ planned: Int,
        _ judged: Int
    ) -> FloorPerson {
        let person = FloorPerson(
            id: UUID(),
            name: name,
            bio: bio,
            photo: photo,
            markets: judged > 0 ? ["futures"] : [],
            following: following,
            followsMe: followsMe,
            followers: judged / 2,
            follows: judged / 3,
            planned: planned,
            judged: judged
        )
        who.append(person)
        return person
    }

    private func room(_ people: [FloorPerson], _ title: String?, _ messages: [FloorMessage]) {
        let id = UUID()
        rooms.append(
            FloorChat(
                id: id,
                group: title != nil,
                mine: title != nil && messages.isEmpty,
                title: title ?? "",
                people: people.map { .init(id: $0.id, name: $0.name, photo: $0.photo) },
                at: messages.last?.at ?? Clock.now,
                last: messages.last
            )
        )
        lines[id] = messages
    }

    private func hidden(_ id: UUID) -> Bool { who.contains { $0.id == id && $0.blocked } }
    private func check(_ words: String) throws {
        if words.lowercased().contains("kys") { throw FloorProblem.wordNotAllowed }
    }

    func me() async throws -> FloorMe { mine }
    func sign(version: Int) async throws {
        mine.signed = version
        defaults.set(version, forKey: "pretend.signed")
    }
    func save(_ me: FloorMe) async throws {
        try check(me.bio)
        if who.contains(where: { $0.name == me.name }) { throw FloorProblem.alreadyTaken }
        mine = me
    }
    func save(photo: Data) async throws { mine.photo = PretendPictures.keep(photo) }

    func feed(of person: UUID?, following: Bool, before: Date?) async throws -> [FloorItem] {
        items.filter { item in
            item.shared && !hidden(item.by) && (person == nil || item.by == person)
                && (before == nil || item.at < before!)
                && (!following || who.contains { $0.id == item.by && $0.following })
        }.sorted { $0.at > $1.at }
    }
    func thread(_ ref: FloorItem.Ref) async throws -> FloorThread? {
        if ref.kind == .trade, !items.contains(where: { $0.ref == ref }),
            let trade = ledger.book.trades.first(where: { $0.id == ref.id })
        {
            let tags =
                [trade.inPlan ? "planned" : "unplanned"]
                + (trade.tag.map { tag in
                    switch tag {
                    case .chased: ["chased"]
                    case .gettingBack: ["revenge"]
                    case .tooBig: ["oversized"]
                    case .movedStop: ["moved_stop"]
                    case .bored: ["boredom"]
                    case .missingIt: ["fomo"]
                    }
                } ?? [])
            items.append(
                FloorItem(
                    kind: .trade,
                    id: trade.id,
                    at: trade.at,
                    by: mine.id,
                    name: mine.name,
                    photo: mine.photo,
                    symbol: trade.market,
                    side: trade.side.rawValue,
                    result: trade.result,
                    tags: tags,
                    body: trade.note,
                    shared: false
                )
            )
        }
        return items.first { $0.ref == ref }.map {
            FloorThread(item: $0, replies: (said[ref.id] ?? []).filter { !hidden($0.by) })
        }
    }
    private func change(_ ref: FloorItem.Ref, _ change: (inout FloorItem) -> Void) {
        if let i = items.firstIndex(where: { $0.ref == ref }) { change(&items[i]) }
    }
    func props(_ ref: FloorItem.Ref, on: Bool) async throws {
        change(ref) {
            if $0.mine != on {
                $0.mine = on
                $0.props += on ? 1 : -1
            }
        }
    }
    func post(_ body: String, picture: Data?) async throws {
        try check(body)
        items.append(
            FloorItem(
                kind: .post,
                id: UUID(),
                at: Clock.now,
                by: mine.id,
                name: mine.name,
                photo: mine.photo,
                body: body,
                picture: picture.map { PretendPictures.keep($0) }
            )
        )
    }
    func remove(_ ref: FloorItem.Ref) async throws {
        if ref.kind == .trade { try await share(trade: ref.id, on: false) } else { items.removeAll { $0.ref == ref } }
    }
    func share(trade: UUID, on: Bool) async throws { change(.init(kind: .trade, id: trade)) { $0.shared = on } }

    private func say(on id: UUID, _ kind: FloorReply.Kind, _ body: String, reason: Callout? = nil, under: UUID? = nil)
        throws
    {
        try check(body)
        said[id, default: []].append(
            FloorReply(
                kind: kind,
                id: UUID(),
                by: mine.id,
                name: mine.name,
                photo: mine.photo,
                body: body,
                reason: reason?.rawValue,
                under: under,
                at: Clock.now
            )
        )
        if let i = items.firstIndex(where: { $0.id == id }) {
            items[i].replies = said[id]!.filter { $0.under == nil }.count
        }
    }
    func reply(to ref: FloorItem.Ref, _ body: String) async throws {
        try say(on: ref.id, ref.kind == .trade ? .comment : .postComment, body)
    }
    func callOut(trade: UUID, _ what: Callout, _ body: String) async throws {
        try say(on: trade, .callout, body, reason: what)
    }
    func answer(callout: UUID, _ body: String) async throws {
        if let id = said.first(where: { $0.value.contains { $0.id == callout } })?.key {
            try say(on: id, .calloutReply, body, under: callout)
        }
    }
    func remove(_ reply: FloorReply) async throws {
        for id in said.keys {
            said[id]!.removeAll { $0.id == reply.id || $0.under == reply.id }
            change(items.first { $0.id == id }?.ref ?? .init(kind: .post, id: id)) {
                $0.replies = said[id]!.filter { $0.under == nil }.count
            }
        }
    }

    func person(_ id: UUID) async throws -> FloorPerson? {
        if id == mine.id {
            let shared = items.filter { $0.by == id && $0.shared && $0.inPlan != nil }
            return FloorPerson(
                id: id,
                name: mine.name,
                bio: mine.bio,
                photo: mine.photo,
                markets: mine.markets,
                followers: 3,
                follows: who.filter(\.following).count,
                planned: shared.filter { $0.inPlan == true }.count,
                judged: shared.count
            )
        }
        return who.first { $0.id == id }
    }
    func people(_ search: String, _ relation: Relation) async throws -> [FloorPerson] {
        who.filter { person in
            (search.isEmpty || person.name.contains(search.lowercased())) && person.blocked == (relation == .blocked)
                && (relation != .mutual || person.canWrite)
        }
    }
    private func change(_ id: UUID, _ change: (inout FloorPerson) -> Void) {
        if let i = who.firstIndex(where: { $0.id == id }) { change(&who[i]) }
    }
    func follow(_ id: UUID, on: Bool) async throws {
        change(id) {
            if $0.following != on {
                $0.following = on
                $0.followers! += on ? 1 : -1
            }
        }
    }
    func block(_ id: UUID, on: Bool) async throws {
        change(id) {
            $0.blocked = on
            if on {
                $0.following = false
                $0.followsMe = false
            }
        }
    }
    func report(_ what: Reported, _ reason: ReportReason) async throws {
        items.removeAll { $0.id == what.id }
        for id in said.keys { said[id]!.removeAll { $0.id == what.id } }
        for id in lines.keys { lines[id]!.removeAll { $0.id == what.id } }
    }

    func chats() async throws -> [FloorChat] {
        rooms.filter { $0.group || !hidden($0.people[0].id) }.sorted { $0.at > $1.at }
    }
    func messages(in chat: UUID, since: Date?) async throws -> [FloorMessage] {
        (lines[chat] ?? []).filter { !hidden($0.by) && (since == nil || $0.at >= since!) }
    }
    func send(_ body: String, to chat: UUID) async throws -> FloorMessage {
        try check(body)
        let message = FloorMessage(id: UUID(), by: mine.id, name: mine.name, body: body, at: Clock.now)
        put(message, in: chat)
        // Somebody writes back, so there is something to see.
        if let other = rooms.first(where: { $0.id == chat })?.people.first {
            let answer = ["Good. Hold to it.", "What did you say this morning?", "Same here."][
                (lines[chat]?.count ?? 0) % 3
            ]
            Task {
                try? await Task.sleep(for: .seconds(2))
                put(FloorMessage(id: UUID(), by: other.id, name: other.name, body: answer, at: Clock.now), in: chat)
            }
        }
        return message
    }
    private func put(_ message: FloorMessage, in chat: UUID) {
        lines[chat, default: []].append(message)
        if let i = rooms.firstIndex(where: { $0.id == chat }) {
            rooms[i].last = message
            rooms[i].at = message.at
        }
    }
    func chat(with person: UUID) async throws -> UUID {
        if let old = rooms.first(where: { !$0.group && $0.people.first?.id == person }) { return old.id }
        room(who.filter { $0.id == person }, nil, [])
        return rooms.last!.id
    }
    func take(_ person: UUID, outOf chat: UUID) async throws {
        if person == mine.id {
            rooms.removeAll { $0.id == chat }
        } else if let i = rooms.firstIndex(where: { $0.id == chat }) {
            rooms[i].people.removeAll { $0.id == person }
        }
    }
    func group(_ title: String, _ people: [UUID]) async throws -> UUID {
        room(who.filter { people.contains($0.id) }, title, [])
        return rooms.last!.id
    }
}
#endif

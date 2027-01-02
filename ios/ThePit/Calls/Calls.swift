import Foundation
import Observation

/// The call the trader is in, if there is one. Only one at a time.
@MainActor @Observable
final class Calls {
    enum Stage: Equatable {
        case incoming, ringing, joining
        case talking(since: Date)
        /// Why it ended, said for a moment.
        case ended(String)
    }

    struct Call: Equatable {
        var id = UUID()
        var room: Room
        var stage: Stage
        var mine: Bool
        var muted = false
        var loud = false
        var camera = false
        /// My screen is being shared.
        var sharing = false
    }

    /// The parts that differ on a phone, in a simulator and in a test.
    struct Tools {
        var microphone: () async -> Bool
        var camera: () async -> Bool
        var media: (_ routes: [Route]) -> any Sound
        var bell: any Bell
    }

    private(set) var call: Call?
    /// The call is a page of its own. Put away, it's a strip at the top.
    var isOpen = false
    private(set) var people: Set<String> = []
    private(set) var screens: Set<String> = []
    private(set) var problem: String?
    private(set) var sound: (any Sound)?
    /// What I'm writing down during this call. Only I see it until I send it.
    var notes = ""
    /// Notes from calls that are over. They wait here until I send them or throw them away.
    private(set) var unsent: [Notes] = []
    struct Notes: Identifiable, Equatable {
        let id = UUID()
        var room: Room
        var words: String
        /// How long we talked, in seconds.
        var lasted: Double?
    }
    nonisolated static let unanswered = "No answer."
    private(set) var sending = false

    @ObservationIgnored private let sync: Sync
    @ObservationIgnored let tools: Tools?
    @ObservationIgnored let live: Live?
    @ObservationIgnored private var mine: Live.Channel?
    @ObservationIgnored private var mineOf: String?
    @ObservationIgnored private var channel: Live.Channel?
    @ObservationIgnored private var line: CallLine?
    /// People I blocked. In a group's call we don't see or hear each other.
    @ObservationIgnored private var shut: Set<String> = []
    @ObservationIgnored private var limit: Task<Void, Never>?
    @ObservationIgnored private let patience: (ring: Double, answer: Double, lost: Double, said: Double)

    init(
        sync: Sync,
        tools: Tools?,
        live: Live? = nil,
        patience: (ring: Double, answer: Double, lost: Double, said: Double) = (30, 40, 20, 3)
    ) {
        self.sync = sync
        self.tools = tools
        self.patience = patience
        self.live =
            live
            ?? sync.server.map { server in
                Live(address: server.address, key: server.key) { [weak sync] in
                    guard let sync else { throw Server.Failure.refused }
                    return try await sync.asking { _, session in session.access }
                }
            }
        tools?.bell.hand(to: self)
    }

    #if DEBUG
    /// Calls with nobody on the other end, for pictures and tests.
    var pretending = false
    /// And nobody picks up.
    var silent = false
    #else
    private let pretending = false, silent = false
    #endif

    var pretends: Bool { pretending }
    var canCall: Bool { pretending || sync.isOn && live != nil && tools != nil }
    private var me: String? { sync.session?.user.key }

    // MARK: Being reachable

    /// Listens for calls while signed in. Called when the app opens and when the account changes.
    func listen() {
        guard let live else { return }
        guard let me, canCall else {
            if let mine { live.leave(mine) }
            mine = nil
            mineOf = nil
            if call != nil { finish(nil) }
            return
        }
        guard mineOf != me else {
            live.check()
            return
        }
        if let mine { live.leave(mine) }
        mineOf = me
        mine = live.join("user-calls-\(me)")
        mine?.onEvent = { [weak self] event, payload in
            guard event == "call-invite", let id = (payload["roomId"] as? String).flatMap(UUID.init) else { return }
            Task { await self?.invited(to: id) }
        }
    }

    /// Someone is calling, heard over the live line. Whatever the invitation says, the room itself says who it is.
    func invited(to id: UUID) async {
        guard call == nil || isEnded, let room = try? await sync.asking({ try await $0.room(id, $1) }), !room.isGroup,
            call == nil || isEnded
        else { return }
        arrive(Call(room: room, stage: .incoming, mine: false))
    }

    /// Someone is calling, and the phone was woken for it. The phone is already ringing.
    func woken(by call: Call) {
        guard self.call == nil || isEnded else {
            tools?.bell.end(call.id, .busy)
            return
        }
        arrive(call, rung: true)
    }

    private var isEnded: Bool { if case .ended = call?.stage { true } else { false } }

    private func arrive(_ new: Call, rung: Bool = false) {
        clear()
        call = new
        isOpen = !(tools?.bell.rings ?? false)
        if !rung {
            Task {
                // Turned away by Focus or a blocked caller: then it doesn't ring here either.
                if await tools?.bell.ring(new) == false, call?.id == new.id, call?.stage == .incoming { finish(nil) }
            }
        }
        // Listening in shows when the caller gives up, or when I answered on something else.
        var seen = false
        let other = new.room.other
        watch(new.room) { [weak self] people in
            guard let self, call?.id == new.id, call?.stage == .incoming else { return }
            if let me, people.contains(me) {
                finish("Answered somewhere else.")
                return
            }
            if let other, people.contains(other) {
                seen = true
            } else if seen {
                finish("Missed a call from \(new.room.name).")
            }
        }
        wait(patience.ring) { [weak self] in
            guard self?.call?.id == new.id, self?.call?.stage == .incoming else { return }
            self?.finish("Missed a call from \(new.room.name).")
        }
    }

    // MARK: Calling

    func start(_ room: Room) async {
        guard canCall, call == nil || isEnded else {
            isOpen = call != nil
            return
        }
        clear()
        problem = nil
        let new = Call(room: room, stage: room.isGroup ? .joining : .ringing, mine: true)
        call = new
        isOpen = true
        if pretending {
            try? await Task.sleep(for: .seconds(4))
            if call?.id == new.id, silent {
                finish(Self.unanswered)
                return
            }
            if call?.id == new.id { call?.stage = .talking(since: Clock.now) }
            return
        }
        if let other = room.other, (try? await sync.asking({ try await $0.mutual(other, $1) })) == false {
            if call?.id == new.id { finish("\(room.name) and I have to follow each other before we can call.") }
            return
        }
        guard call?.id == new.id, await enter(new) else { return }
        tools?.bell.started(new)
        do {
            try await sync.asking { server, session in
                let name = (try? await server.myName(session)) ?? "Someone"
                if let other = room.other { try? await server.ring(other, room, as: name, session) }
                // A group that is already talking doesn't need telling.
                if !room.isGroup || self.people.subtracting([session.user.key]).isEmpty {
                    try await server.announce(room, as: name, session)
                }
            }
        } catch {
            guard call?.id == new.id, people.count < 2 else { return }
            finish("Couldn’t reach \(Bundle.main.appName).")
            return
        }
        guard !room.isGroup else { return }
        wait(patience.answer) { [weak self] in
            guard self?.call?.id == new.id, self?.call?.stage == .ringing else { return }
            self?.finish(Self.unanswered)
        }
    }

    func answer() async {
        guard var now = call, now.stage == .incoming else { return }
        limit?.cancel()
        now.stage = .joining
        call = now
        isOpen = true
        if pretending {
            call?.stage = .talking(since: Clock.now)
            return
        }
        tools?.bell.answered(now)
        guard await enter(now) else { return }
        wait(patience.lost) { [weak self] in
            guard self?.call?.id == now.id, self?.call?.stage == .joining else { return }
            self?.finish("The call didn’t connect.")
        }
    }

    /// Not now. The caller is told, if they're on the app.
    func decline() {
        guard let call, call.stage == .incoming else { return }
        if let channel, let me { live?.tell(channel, "declined", ["from": me]) }
        finish(nil)
    }

    func hangUp() { finish(nil) }

    /// Puts away the page that says how a call ended.
    func dismiss() {
        if isEnded {
            limit?.cancel()
            call = nil
            isOpen = !unsent.isEmpty
        }
    }

    /// Puts the notes in the chat, or keeps them here when that didn't work.
    func send(_ notes: Notes) async {
        guard !sending else { return }
        sending = true
        problem = nil
        do {
            if !pretending { try await sync.asking { try await $0.send(notes: notes.words, to: notes.room, $1) } }
            throwAway(notes)
        } catch { problem = "They didn’t send. They’re still here." }
        sending = false
    }

    func throwAway(_ notes: Notes) {
        unsent.removeAll { $0.id == notes.id }
        problem = nil
        if unsent.isEmpty, call == nil { isOpen = false }
    }

    private func enter(_ now: Call) async -> Bool {
        guard let tools, let live, let me else {
            finish(nil)
            return false
        }
        guard await tools.microphone() else {
            finish("\(Bundle.main.appName) needs the microphone. Turn it on in the iPhone’s Settings.")
            return false
        }
        if now.room.isGroup {
            // Without knowing this, a call could connect me to someone I blocked.
            guard let blocked = try? await sync.asking({ try await $0.shutOut($1) }) else {
                if call?.id == now.id { finish("Couldn’t reach \(Bundle.main.appName).") }
                return false
            }
            guard call?.id == now.id else { return false }
            shut = blocked
        }
        let routes = (try? await sync.asking { await $0.routes($1) }) ?? Route.free
        guard call?.id == now.id else { return false }
        let sound = tools.media(routes)
        self.sound = sound
        sound.onScreens = { [weak self] in self?.screens = $0 }
        tools.bell.use(sound)
        if channel == nil { watch(now.room) { _ in } }
        let channel = channel!
        let line = CallLine(
            me: me,
            send: { [weak self] signal in
                guard let self, let channel = self.channel else { return }
                live.tell(channel, "signal", signal.payload)
            },
            make: { sound.peer($0, $1) }
        )
        self.line = line
        line.shut(out: shut)
        line.onState = { [weak self] in self?.heard(from: $0, $1) }
        line.onScreen = { sound.screen($0, $1, $2) }
        line.onLeft = { [weak self] id in
            sound.forget(id)
            self?.gone(id)
        }
        channel.onEvent = { [weak self] event, payload in
            if event == "signal", let signal = Signal(payload) { line.hear(signal) }
            if event == "declined", let self, call?.room.isGroup == false, call?.stage == .ringing {
                finish("\(call!.room.name) can’t talk now.")
            }
        }
        channel.onPeople = { [weak self] people in
            guard let self else { return }
            let people = people.subtracting(shut)
            let left = self.people.subtracting(people)
            self.people = people
            line.see(people)
            for id in left where line.peers[id]?.state != .connected { gone(id) }
        }
        if channel.joined {
            line.enter()
            live.appear(me, in: channel)
            line.see(channel.people)
        } else {
            live.appear(me, in: channel)
        }
        var entered = channel.joined
        channel.onJoined = {
            if entered {
                live.tell(channel, "signal", Signal(from: me, .ready).payload)
            } else {
                entered = true
                line.enter()
            }
        }
        people = channel.people.subtracting(shut)
        channel.onRefused = { [weak self] in self?.finish("This call isn’t open to me.") }
        return true
    }

    /// I just blocked someone. If we're in a call together, that ends here.
    func shut(out person: UUID) {
        shut.insert(person.key)
        guard let call else { return }
        if call.room.other == person.key {
            finish(nil)
            return
        }
        line?.shut(out: [person.key])
        people.remove(person.key)
    }

    private func heard(from id: String, _ state: PeerState) {
        guard var now = call else { return }
        switch state {
        case .connected:
            limit?.cancel()
            sound?.ringing(false)
            if case .talking = now.stage { return }
            now.stage = .talking(since: Clock.now)
            call = now
            tools?.bell.connected(now)
        case .lost:
            guard !now.room.isGroup else { return }
            wait(patience.lost) { [weak self] in
                guard let self, call?.id == now.id, line?.peers[id]?.state != .connected else { return }
                finish("The connection was lost.")
            }
        case .connecting, .closed: break
        }
    }

    /// A direct call is over when the other person leaves. A group goes on.
    private func gone(_ id: String) {
        guard let now = call, !now.room.isGroup, id == now.room.other, case .talking = now.stage else { return }
        finish("\(now.room.name) hung up.")
    }

    // MARK: During the call

    func mute(_ on: Bool) {
        guard call != nil, call?.muted != on else { return }
        call?.muted = on
        sound?.muted = on
        if let call { tools?.bell.muted(call) }
    }

    func loud(_ on: Bool) {
        call?.loud = on
        sound?.loud = on
    }

    func camera(_ on: Bool) async {
        problem = nil
        if on, await tools?.camera() != true {
            problem = "The camera is off for \(Bundle.main.appName) in the iPhone’s Settings."
            return
        }
        guard call != nil, let sound else { return }
        guard sound.show(on) else {
            problem = "The camera isn’t working right now."
            return
        }
        call?.camera = on
        // Nobody holds a phone to their ear on video.
        if on { loud(true) }
    }

    /// The iPhone started or stopped recording my screen. Returns false when nobody is there to see it.
    @discardableResult
    func share(_ on: Bool) -> Bool {
        guard call?.sharing != on else { return true }
        guard let call, let sound, let line else { return false }
        if on { guard case .talking = call.stage else { return false } }
        self.call?.sharing = on
        line.share(sound.share(on), on)
        return true
    }

    // MARK: Ending

    private func finish(_ why: String?) {
        guard var now = call, !isEnded else { return }
        let words = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty {
            var lasted: Double?
            if case .talking(let since) = now.stage { lasted = Clock.now.timeIntervalSince(since) }
            unsent.append(Notes(room: now.room, words: words, lasted: lasted))
        }
        let end: BellEnd =
            now.stage == .ringing
            ? .unanswered : why == nil ? .me : why == "Answered somewhere else." ? .elsewhere : .them
        clear()
        tools?.bell.end(now.id, end)
        guard let why else {
            call = nil
            isOpen = !unsent.isEmpty
            return
        }
        now.stage = .ended(why)
        now.camera = false
        now.sharing = false
        call = now
        // Nobody answered: I may want to call again or write, so the page waits for me.
        if why == Self.unanswered { return }
        // A problem is worth reading, so the page opens for it. A call missed behind the phone's own ring isn't.
        wait(patience.said) { [weak self] in if self?.call?.id == now.id { self?.dismiss() } }
    }

    private func clear() {
        limit?.cancel()
        line?.leave()
        line = nil
        if let channel { live?.leave(channel) }
        channel = nil
        sound?.stop()
        sound = nil
        people = []
        screens = []
        shut = []
        problem = nil
        notes = ""
    }

    private func watch(_ room: Room, _ seen: @escaping (Set<String>) -> Void) {
        channel = live?.join("call:\(room.id.key)")
        channel?.onPeople = { [weak self] in
            self?.people = $0
            seen($0)
        }
    }

    private func wait(_ seconds: Double, _ then: @escaping @MainActor () -> Void) {
        limit?.cancel()
        limit = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { then() }
        }
    }

    #if DEBUG
    /// A call for pictures.
    func pretend(_ call: Call, sound: (any Sound)? = nil, people: Set<String> = []) {
        self.call = call
        self.people = people
        self.sound = sound
        pretending = true
        isOpen = true
    }
    #endif
}

/// The voices and cameras of a call.
@MainActor protocol Sound: AnyObject {
    var muted: Bool { get set }
    var loud: Bool { get set }
    var onScreens: (Set<String>) -> Void { get set }
    func peer(_ id: String, _ news: @escaping @MainActor (PeerNews) -> Void) -> any Peer
    /// Turns my camera on or off. False when there isn't one.
    func show(_ on: Bool) -> Bool
    /// Adds my screen to the call or takes it out. Returns the name of its stream.
    func share(_ on: Bool) -> String
    func screen(_ id: String, _ stream: String, _ on: Bool)
    func forget(_ id: String)
    /// The phone has given the call its audio, or taken it back.
    func audio(_ on: Bool)
    /// The tone I hear while the other phone rings.
    func ringing(_ on: Bool)
    func stop()
}

enum BellEnd { case me, them, unanswered, elsewhere, busy }

/// How the phone rings and shows the call outside the app.
@MainActor protocol Bell: AnyObject {
    /// False where the phone can't ring by itself, so the app shows its own page.
    var rings: Bool { get }
    func hand(to calls: Calls)
    func ring(_ call: Calls.Call) async -> Bool
    func started(_ call: Calls.Call)
    func answered(_ call: Calls.Call)
    func connected(_ call: Calls.Call)
    func muted(_ call: Calls.Call)
    func use(_ sound: any Sound)
    func end(_ id: UUID, _ why: BellEnd)
}

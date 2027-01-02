import Foundation

/// What the two ends of a call say to each other, in the website’s own words, so a phone can call a browser.
struct Signal: Equatable {
    struct Session: Equatable {
        var type: String
        var sdp: String
        /// The fingerprint line, which stays the same for as long as the connection does.
        var key: String {
            sdp.split(whereSeparator: \.isNewline).first { $0.hasPrefix("a=fingerprint:") }.map(String.init) ?? ""
        }
    }
    struct Ice: Equatable {
        var candidate: String
        var mid: String?
        var line: Int32
    }
    enum Body: Equatable {
        case ready, left
        case offer(Session)
        case answer(Session)
        case ice(Ice)
        case screenStart(String)
        case screenStop(String)
    }

    var from: String
    var to: String?
    var body: Body

    init(from: String, to: String? = nil, _ body: Body) {
        self.from = from
        self.to = to
        self.body = body
    }

    init?(_ payload: [String: Any]) {
        guard let kind = payload["kind"] as? String, let from = payload["from"] as? String else { return nil }
        let data = payload["data"] as? [String: Any]
        self.from = from.lowercased()
        to = (payload["to"] as? String)?.lowercased()
        func session() -> Session? {
            guard let type = data?["type"] as? String, let sdp = data?["sdp"] as? String else { return nil }
            return Session(type: type, sdp: sdp)
        }
        switch kind {
        case "peer-ready": body = .ready
        case "peer-left": body = .left
        case "offer":
            guard let session = session() else { return nil }
            body = .offer(session)
        case "answer":
            guard let session = session() else { return nil }
            body = .answer(session)
        case "ice-candidate":
            guard let data, let candidate = data["candidate"] as? String else { return nil }
            body = .ice(
                Ice(
                    candidate: candidate,
                    mid: data["sdpMid"] as? String,
                    line: (data["sdpMLineIndex"] as? NSNumber)?.int32Value ?? 0
                )
            )
        case "screen-start":
            guard let id = data?["streamId"] as? String else { return nil }
            body = .screenStart(id)
        case "screen-stop":
            guard let id = data?["streamId"] as? String else { return nil }
            body = .screenStop(id)
        default: return nil
        }
    }

    var payload: [String: Any] {
        var all: [String: Any] = ["from": from, "sent_at": ISO8601DateFormatter().string(from: .now)]
        if let to { all["to"] = to }
        switch body {
        case .ready: all["kind"] = "peer-ready"
        case .left: all["kind"] = "peer-left"
        case .offer(let session):
            all["kind"] = "offer"
            all["data"] = ["type": "offer", "sdp": session.sdp]
        case .answer(let session):
            all["kind"] = "answer"
            all["data"] = ["type": "answer", "sdp": session.sdp]
        case .ice(let ice):
            all["kind"] = "ice-candidate"
            all["data"] =
                ["candidate": ice.candidate, "sdpMid": ice.mid as Any? ?? NSNull(), "sdpMLineIndex": Int(ice.line)]
                as [String: Any]
        case .screenStart(let id):
            all["kind"] = "screen-start"
            all["data"] = ["streamId": id]
        case .screenStop(let id):
            all["kind"] = "screen-stop"
            all["data"] = ["streamId": id]
        }
        return all
    }
}

enum PeerState { case connecting, connected, lost, closed }

/// The connection to one other person. The real one is in Media; tests use a pretend one.
@MainActor protocol Peer: AnyObject {
    var settled: Bool { get }
    var state: PeerState { get }
    func offer() async throws -> Signal.Session
    func answer() async throws -> Signal.Session
    /// Takes the other side’s words, dropping an offer of our own that is still open.
    func take(_ session: Signal.Session) async throws
    func add(_ ice: Signal.Ice) async throws
    /// Puts my voice, and my camera if it’s on, into the connection.
    func bring()
    func restart()
    func close()
}

enum PeerNews {
    case wantsOffer
    case ice(Signal.Ice)
    case state(PeerState)
}

/// Keeps one connection to each person in a call. The same rules as the website’s: of any two people, the one
/// whose id comes first makes the offer, and gives way if both speak at once.
@MainActor final class CallLine {
    let me: String
    private let send: (Signal) -> Void
    private let make: (_ id: String, _ news: @escaping @MainActor (PeerNews) -> Void) -> any Peer
    private(set) var peers: [String: any Peer] = [:]
    private var early: [String: [Signal.Ice]] = [:]
    private var described: Set<String> = []
    /// The key each person’s connection is locked with. A new one means they came back with a new connection.
    private var keys: [String: String] = [:]
    private var refusals: [String: Int] = [:]
    private var wanting: Set<String> = []
    private var offered: [String: Signal.Session] = [:]
    private var jobs: Task<Void, Never>?
    private var over = false
    /// The stream my shared screen is in, told to everyone who comes in later too.
    private var screen: String?

    /// People I blocked. They and I get no connection, also when we're in the same group.
    private var shut: Set<String> = []

    var onState: (_ id: String, _ state: PeerState) -> Void = { _, _ in }
    var onScreen: (_ id: String, _ stream: String, _ on: Bool) -> Void = { _, _, _ in }
    var onLeft: (_ id: String) -> Void = { _ in }

    init(
        me: String,
        send: @escaping (Signal) -> Void,
        make: @escaping (String, @escaping @MainActor (PeerNews) -> Void) -> any Peer
    ) {
        self.me = me
        self.send = send
        self.make = make
    }

    /// Says I’m here. The goodbye first clears a connection left over from a call that was cut off.
    func enter() {
        send(Signal(from: me, .left))
        send(Signal(from: me, .ready))
    }

    func leave() {
        guard !over else { return }
        over = true
        send(Signal(from: me, .left))
        for peer in peers.values { peer.close() }
        peers = [:]
    }

    /// Says that one of my streams is a screen, or that it's over.
    func share(_ stream: String, _ on: Bool) {
        screen = on ? stream : nil
        send(Signal(from: me, on ? .screenStart(stream) : .screenStop(stream)))
    }

    /// My camera or screen came or went, so every connection gets what's missing.
    func bring() { for peer in peers.values { peer.bring() } }

    func shut(out people: Set<String>) {
        shut.formUnion(people)
        for id in people where peers[id] != nil {
            send(Signal(from: me, to: id, .left))
            drop(id)
            onLeft(id)
        }
    }

    /// Who is in the call, as the server sees it.
    func see(_ people: Set<String>) {
        for id in people where me < id { work { self.reach(id) } }
    }

    func hear(_ signal: Signal) {
        guard signal.from != me, signal.to == nil || signal.to == me else { return }
        work { await self.handle(signal) }
    }

    /// One thing at a time, in the order it arrived.
    private func work(_ job: @escaping @MainActor () async -> Void) {
        let before = jobs
        jobs = Task {
            await before?.value
            if !over { await job() }
        }
    }

    /// For tests: everything heard so far has been dealt with.
    func idle() async { await jobs?.value }

    private func reach(_ id: String) {
        guard !shut.contains(id) else { return }
        if let peer = peers[id] {
            if peer.state != .closed { return }
            drop(id)
        }
        peer(id).bring()
    }

    private func peer(_ id: String) -> any Peer {
        if let peer = peers[id] { return peer }
        let peer = make(id) { [weak self] news in self?.told(id, news) }
        peers[id] = peer
        return peer
    }

    private func drop(_ id: String) {
        peers.removeValue(forKey: id)?.close()
        early[id] = nil
        keys[id] = nil
        offered[id] = nil
        described.remove(id)
        wanting.remove(id)
    }

    private func told(_ id: String, _ news: PeerNews) {
        guard !over, peers[id] != nil else { return }
        switch news {
        case .wantsOffer: work { await self.offer(id) }
        case .ice(let ice): send(Signal(from: me, to: id, .ice(ice)))
        case .state(let state):
            // Only one side restarts, or the two restarts trip over each other.
            if state == .lost, me < id { peers[id]?.restart() }
            onState(id, state)
        }
    }

    private func offer(_ id: String) async {
        guard let peer = peers[id] else { return }
        guard peer.settled else {
            wanting.insert(id)
            return
        }
        wanting.remove(id)
        if let session = try? await peer.offer(), peers[id] === peer {
            offered[id] = session
            send(Signal(from: me, to: id, .offer(session)))
        }
    }

    private func handle(_ signal: Signal) async {
        let id = signal.from
        guard !shut.contains(id) else { return }
        switch signal.body {
        case .ready:
            if let screen { send(Signal(from: me, to: id, .screenStart(screen))) }
            if let peer = peers[id], peer.state != .closed {
                // They may have come in after my offer went out, and never heard it.
                if !peer.settled, let session = offered[id] { send(Signal(from: me, to: id, .offer(session))) }
                return
            }
            drop(id)
            if me < id { reach(id) }
        case .left:
            drop(id)
            onLeft(id)
        case .screenStart(let stream): onScreen(id, stream, true)
        case .screenStop(let stream): onScreen(id, stream, false)
        case .offer(let session):
            if let known = keys[id], known != session.key { drop(id) }
            let peer = peer(id)
            let clash = !peer.settled
            if clash, id < me { return }
            do {
                try await peer.take(session)
                keys[id] = session.key
                peer.bring()
                let answer = try await peer.answer()
                guard peers[id] === peer else { return }
                send(Signal(from: me, to: id, .answer(answer)))
                await caughtUp(id, peer)
                // My own offer gave way, so what it was for is offered again.
                if clash { await offer(id) }
            } catch { refuse(id, peer) }
        case .answer(let session):
            guard let peer = peers[id], !peer.settled else { return }
            if let known = keys[id], known != session.key {
                refuse(id, peer)
                return
            }
            do {
                try await peer.take(session)
                keys[id] = session.key
                await caughtUp(id, peer)
            } catch {
                refuse(id, peer)
                return
            }
            if wanting.contains(id) { await offer(id) }
        case .ice(let ice):
            if let peer = peers[id], described.contains(id) {
                try? await peer.add(ice)
            } else {
                early[id, default: []].append(ice)
            }
        }
    }

    /// The other side’s words made no sense to this connection, so both start over with a new one.
    private func refuse(_ id: String, _ peer: any Peer) {
        guard peers[id] === peer else { return }
        drop(id)
        refusals[id, default: 0] += 1
        guard refusals[id]! <= 3 else { return }
        send(Signal(from: me, to: id, .left))
        send(Signal(from: me, to: id, .ready))
        if me < id { reach(id) }
    }

    private func caughtUp(_ id: String, _ peer: any Peer) async {
        described.insert(id)
        for ice in early.removeValue(forKey: id) ?? [] { try? await peer.add(ice) }
    }
}

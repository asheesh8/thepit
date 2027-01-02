import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The live line to ThePit’s server: call signals, who is in a call, and new messages as they’re written.
/// It speaks to Supabase Realtime the way the website does, and gets itself back after a lost connection.
@MainActor final class Live {
    struct Socket {
        var send: (String) async throws -> Void
        var next: () async throws -> String
        var close: () -> Void
    }

    /// One topic the phone listens to.
    @MainActor final class Channel {
        let topic: String
        /// Private topics are checked by the server’s rules for who may listen and who may send.
        fileprivate let isPrivate: Bool
        fileprivate let table: String?
        /// Who to say is here. Nil only listens.
        fileprivate(set) var me: String?
        fileprivate var ref = ""
        fileprivate(set) var joined = false
        fileprivate(set) var refused = false
        fileprivate var waiting: [(String, [String: Any])] = []
        fileprivate var metas: [String: [String: String]] = [:]
        private(set) var people: Set<String> = []

        var onEvent: (_ event: String, _ payload: [String: Any]) -> Void = { _, _ in }
        var onPeople: (Set<String>) -> Void = { _ in }
        var onRow: ([String: Any]) -> Void = { _ in }
        var onJoined: () -> Void = {}
        var onRefused: () -> Void = {}

        fileprivate init(topic: String, isPrivate: Bool, table: String?, me: String?) {
            self.topic = topic
            self.isPrivate = isPrivate
            self.table = table
            self.me = me
        }

        fileprivate func presence(_ payload: [String: Any], whole: Bool) {
            func read(_ value: Any?) -> [String: [String: String]] {
                ((value as? [String: Any]) ?? [:]).mapValues { entry in
                    let metas = ((entry as? [String: Any])?["metas"] as? [[String: Any]]) ?? []
                    return Dictionary(
                        metas.compactMap { meta in
                            (meta["phx_ref"] as? String).map { ($0, (meta["user_id"] as? String ?? "").lowercased()) }
                        },
                        uniquingKeysWith: { $1 }
                    )
                }
            }
            if whole {
                metas = read(payload)
            } else {
                for (key, joins) in read(payload["joins"]) { metas[key, default: [:]].merge(joins) { $1 } }
                for (key, leaves) in read(payload["leaves"]) { for ref in leaves.keys { metas[key]?[ref] = nil } }
            }
            people = Set(metas.values.flatMap(\.values)).subtracting([""])
            onPeople(people)
        }
    }

    private let address: URL
    private let key: String
    /// A sign-in that is still good.
    private let token: () async throws -> String
    private let dial: (URL) async throws -> Socket
    private let beat: Duration
    private var channels: [Channel] = []
    private var socket: Socket?
    private var running: Task<Void, Never>?
    private var heart: Task<Void, Never>?
    private var sent = ""
    private var count = 0
    private var unanswered: String?
    private(set) var connected = false

    init(
        address: URL,
        key: String,
        beat: Duration = .seconds(20),
        dial: @escaping (URL) async throws -> Socket = Live.overTheNetwork,
        token: @escaping () async throws -> String
    ) {
        self.address = address
        self.key = key
        self.beat = beat
        self.dial = dial
        self.token = token
    }

    static func overTheNetwork(_ url: URL) async throws -> Socket {
        let task = URLSession.shared.webSocketTask(with: url)
        task.maximumMessageSize = 4 << 20
        task.resume()
        return Socket(
            send: { try await task.send(.string($0)) },
            next: {
                switch try await task.receive() {
                case .string(let text): return text
                case .data(let data): return String(decoding: data, as: UTF8.self)
                @unknown default: return ""
                }
            },
            close: { task.cancel(with: .normalClosure, reason: nil) }
        )
    }

    // MARK: Topics

    func join(_ topic: String, isPrivate: Bool = true, table: String? = nil, me: String? = nil) -> Channel {
        let channel = Channel(topic: topic, isPrivate: isPrivate, table: table, me: me)
        channels.append(channel)
        if connected { Task { await knock(channel) } } else { start() }
        return channel
    }

    /// Goes from only listening to being there, where others can see it.
    func appear(_ me: String, in channel: Channel) {
        channel.me = me
        if channel.joined { track(channel) }
    }

    func leave(_ channel: Channel) {
        guard let i = channels.firstIndex(where: { $0 === channel }) else { return }
        channels.remove(at: i)
        channel.onEvent = { _, _ in }
        channel.onPeople = { _ in }
        channel.onRow = { _ in }
        channel.onJoined = {}
        channel.onRefused = {}
        if connected, !channel.ref.isEmpty {
            if channel.me != nil { push(channel, "presence", ["type": "presence", "event": "untrack"]) }
            push(channel, "phx_leave", [:])
        }
        channel.joined = false
        // The goodbye is given a moment to get out first.
        if channels.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(1))
                if channels.isEmpty { stop() }
            }
        }
    }

    /// Tells everyone on the topic. Held until the topic is joined, in order.
    func tell(_ channel: Channel, _ event: String, _ payload: [String: Any]) {
        guard channel.joined else {
            channel.waiting.append((event, payload))
            return
        }
        push(channel, "broadcast", ["type": "broadcast", "event": event, "payload": payload])
    }

    func stop() {
        running?.cancel()
        running = nil
        hangUp()
    }

    /// The phone woke up, or the network changed. A dead line is noticed now instead of at the next heartbeat.
    func check() {
        guard !channels.isEmpty else { return }
        if connected {
            Task { await beatOnce() }
        } else {
            stop()
            start()
        }
    }

    // MARK: The line

    private func start() {
        guard running == nil else { return }
        running = Task { [weak self] in
            var tries = 0
            while !Task.isCancelled {
                guard let self, !self.channels.isEmpty else { break }
                if await self.talk() { tries = 0 }
                guard !Task.isCancelled else { break }
                try? await Task.sleep(for: .seconds([1, 2, 5, 10][min(tries, 3)]))
                tries += 1
            }
            if !Task.isCancelled { self?.running = nil }
        }
    }

    /// Stays until the line drops. True if it was ever up.
    private func talk() async -> Bool {
        do {
            sent = try await token()
            var parts = URLComponents(
                url: address.appending(path: "realtime/v1/websocket"),
                resolvingAgainstBaseURL: false
            )!
            parts.scheme = address.scheme == "http" ? "ws" : "wss"
            parts.queryItems = [URLQueryItem(name: "apikey", value: key), URLQueryItem(name: "vsn", value: "1.0.0")]
            let socket = try await dial(parts.url!)
            guard !Task.isCancelled else {
                socket.close()
                return false
            }
            self.socket = socket
        } catch { return false }
        connected = true
        unanswered = nil
        for channel in channels { await knock(channel) }
        heart = Task { [weak self, beat] in
            while !Task.isCancelled {
                try? await Task.sleep(for: beat)
                guard !Task.isCancelled else { return }
                await self?.beatOnce()
            }
        }
        while !Task.isCancelled, let socket, let text = try? await socket.next() { hear(text) }
        if !Task.isCancelled { hangUp() }
        return true
    }

    private func hangUp() {
        heart?.cancel()
        heart = nil
        socket?.close()
        socket = nil
        connected = false
        // People stay as they were, so a short drop doesn’t look like everyone hung up.
        for channel in channels {
            channel.joined = false
            channel.ref = ""
        }
    }

    private func beatOnce() async {
        guard connected else { return }
        // The last one was never answered, so nobody is there.
        if unanswered != nil {
            socket?.close()
            return
        }
        if let new = try? await token(), new != sent {
            sent = new
            for channel in channels where channel.joined { push(channel, "access_token", ["access_token": new]) }
        }
        count += 1
        unanswered = "\(count)"
        write(["topic": "phoenix", "event": "heartbeat", "payload": [String: Any](), "ref": "\(count)"])
    }

    private func knock(_ channel: Channel) async {
        count += 1
        channel.ref = "\(count)"
        channel.joined = false
        var config: [String: Any] = [
            "broadcast": ["ack": false, "self": false], "presence": ["key": "", "enabled": true],
            "private": channel.isPrivate,
        ]
        if let table = channel.table {
            config["postgres_changes"] = [["event": "INSERT", "schema": "public", "table": table]]
        }
        push(channel, "phx_join", ["config": config, "access_token": sent])
    }

    private func track(_ channel: Channel) {
        guard let me = channel.me else { return }
        push(channel, "presence", ["type": "presence", "event": "track", "payload": ["user_id": me]])
    }

    private func push(_ channel: Channel, _ event: String, _ payload: [String: Any]) {
        count += 1
        write([
            "topic": "realtime:" + channel.topic, "event": event, "payload": payload,
            "ref": event == "phx_join" ? channel.ref : "\(count)", "join_ref": channel.ref,
        ])
    }

    /// Everything goes out in the order it was written.
    private var outgoing: Task<Void, Never>?
    private func write(_ message: [String: Any]) {
        guard let socket, let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        let before = outgoing
        let text = String(decoding: data, as: UTF8.self)
        outgoing = Task {
            await before?.value
            try? await socket.send(text)
        }
    }

    private func hear(_ text: String) {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
            let topic = message["topic"] as? String, let event = message["event"] as? String
        else { return }
        let payload = message["payload"] as? [String: Any] ?? [:]
        if topic == "phoenix" {
            if message["ref"] as? String == unanswered { unanswered = nil }
            return
        }
        guard let channel = channels.first(where: { "realtime:" + $0.topic == topic }) else { return }
        switch event {
        case "phx_reply":
            guard message["ref"] as? String == channel.ref, !channel.joined else { return }
            guard payload["status"] as? String == "ok" else {
                channel.refused = true
                channel.onRefused()
                return
            }
            channel.joined = true
            channel.refused = false
            let waiting = channel.waiting
            channel.waiting = []
            for (event, payload) in waiting { tell(channel, event, payload) }
            // What a call says as it enters goes out before the others see it there.
            channel.onJoined()
            track(channel)
        case "broadcast":
            if let name = payload["event"] as? String {
                channel.onEvent(name, payload["payload"] as? [String: Any] ?? [:])
            }
        case "presence_state": channel.presence(payload, whole: true)
        case "presence_diff": channel.presence(payload, whole: false)
        case "postgres_changes":
            if let row = (payload["data"] as? [String: Any])?["record"] as? [String: Any] { channel.onRow(row) }
        case "phx_error", "phx_close":
            // The server dropped this topic. Ask again, unless this is an old goodbye.
            guard let ref = message["join_ref"] as? String ?? message["ref"] as? String, ref == channel.ref else {
                return
            }
            channel.joined = false
            Task {
                try? await Task.sleep(for: .seconds(1))
                if connected, channels.contains(where: { $0 === channel }), !channel.joined { await knock(channel) }
            }
        default: break
        }
    }
}

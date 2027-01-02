import XCTest

@testable import ThePit

/// Real WebRTC, with real sound and picture streams. Who rings whom is tested in ios/LocalServer.
@MainActor final class CallMediaTests: XCTestCase {
    /// One end of a call.
    @MainActor private final class End {
        let media = Media(routes: [])
        var line: CallLine!
        var states: [PeerState] = []
        init(_ me: String, send: @escaping (Signal) -> Void) {
            line = CallLine(me: me, send: send, make: { [media] in media.peer($0, $1) })
            line.onState = { [weak self] in self?.states.append($1) }
            line.onScreen = { [media] in media.screen($0, $1, $2) }
            line.onLeft = { [media] in media.forget($0) }
            media.pretend(Samples.desk, mine: true)
        }
        func frames(from id: String) async -> Int { await count(id, "video", "framesDecoded") }
        func count(_ id: String, _ kind: String, _ what: String) async -> Int { await media.count(id, kind, what) }
    }

    private func wait(
        _ seconds: Double,
        _ what: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ done: () async -> Bool
    ) async {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            if await done() { return }
            try? await Task.sleep(for: .milliseconds(200))
        }
        XCTFail("Never happened: \(what)", file: file, line: line)
    }

    func testTwoPhones() async {
        var one: End!
        var two: End!
        // Through the same JSON the server would carry.
        one = End("a") { signal in
            let sent = Signal(signal.payload)!
            Task { two.line.hear(sent) }
        }
        two = End("b") { signal in
            let sent = Signal(signal.payload)!
            Task { one.line.hear(sent) }
        }
        one.line.enter()
        one.line.see(["a"])
        two.line.enter()
        two.line.see(["a", "b"])
        one.line.see(["a", "b"])
        await wait(20, "pictures both ways") {
            let here = await one.frames(from: "b")
            let there = await two.frames(from: "a")
            return here > 3 && there > 3
        }
        XCTAssertEqual(one.media.pictures.count, 1)
        // One shares a screen, the way the recorder would hand it over.
        one.line.share(one.media.share(true), true)
        let picture = Samples.chart.jpegData(compressionQuality: 0.6)!
        let showing = Task {
            while !Task.isCancelled {
                one.media.take(screen: picture)
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        await wait(15, "the shared screen, known as one") {
            two.media.pictures.contains(where: \.isScreen) && two.media.pictures.count == 2
        }
        showing.cancel()
        one.line.share(one.media.share(false), false)
        await wait(15, "only the camera again") { two.media.pictures.map(\.isScreen) == [false] }
        two.line.leave()
        two.media.stop()
        await wait(5, "the other side is gone") { one.media.pictures.isEmpty && one.line.peers.isEmpty }
        one.line.leave()
        one.media.stop()
    }

    /// Calls a browser running the website's own code. ios/BrowserCall/start.sh opens it; without it there's nothing to
    /// test.
    func testABrowserThatOffers() async throws {
        try await call(room: "first", browser: "00000000-0000-4000-8000-000000000001")
    }
    func testABrowserThatWaits() async throws {
        try await call(room: "last", browser: "ffffffff-0000-4000-8000-000000000001")
    }

    private func call(room: String, browser: String) async throws {
        let me = "88888888-0000-4000-8000-000000000001"
        let home = "http://localhost:8797"
        struct Report: Decodable {
            var joined: Bool
            var states: [String]
            var audio: Int
            var video: Int
        }
        func report() async -> Report? {
            guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "\(home)/report?room=\(room)")!)
            else { return nil }
            return try? JSONDecoder().decode(Report.self, from: data)
        }
        guard await report() != nil else { throw XCTSkip("No browser is waiting. Run ios/BrowserCall/start.sh first.") }

        // In order, as the live line would.
        let (out, queue) = AsyncStream.makeStream(of: Data.self)
        let phone = End(me) { queue.yield(try! JSONSerialization.data(withJSONObject: $0.payload)) }
        let sending = Task {
            for await body in out {
                var request = URLRequest(url: URL(string: "\(home)/say?room=\(room)&me=\(me)")!)
                request.httpMethod = "POST"
                request.httpBody = body
                _ = try? await URLSession.shared.data(for: request)
            }
        }
        let hearing = Task {
            while !Task.isCancelled {
                guard
                    let (data, _) = try? await URLSession.shared.data(
                        from: URL(string: "\(home)/hear?room=\(room)&me=\(me)")!
                    )
                else { continue }
                for payload in (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? [] {
                    if let signal = Signal(payload) { phone.line.hear(signal) }
                }
            }
        }
        defer {
            sending.cancel()
            hearing.cancel()
        }
        try await Task.sleep(for: .milliseconds(500))
        phone.line.enter()
        phone.line.see([me, browser])

        await wait(30, "the browser's camera on the phone") { await phone.frames(from: browser) > 5 }
        await wait(20, "the browser's shared screen, known as one") {
            phone.media.pictures.contains(where: \.isScreen) && phone.media.pictures.count == 2
        }
        await wait(20, "the phone's picture in the browser") { (await report()?.video ?? 0) > 5 }
        let heard = await phone.count(browser, "audio", "packetsReceived")
        let said = await report()
        print(
            "BROWSER CALL \(room): phone heard \(heard) sound packets, browser heard \(said?.audio ?? 0), browser says \(said?.states ?? [])"
        )
        XCTAssertGreaterThan(heard, 20)
        // Only said, not required: the machine this runs on may have no microphone.
        phone.media.audio(true)
        try await Task.sleep(for: .seconds(4))
        print("BROWSER CALL \(room): with the phone's audio on, browser heard \((await report())?.audio ?? 0)")
        phone.line.leave()
        phone.media.stop()
        await wait(10, "the browser hangs up too") { await report()?.states.allSatisfy { $0 == "closed" } == true }
    }
}

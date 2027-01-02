import XCTest

@testable import ThePit

@MainActor final class PlaybookTests: XCTestCase {
    private let sweep = Strategy(
        name: "London sweep",
        words: [.setup: "a sweep of London low", .entry: "the 5-minute closes back inside"]
    )

    private func book() -> Playbook {
        let playbook = Playbook(file: nil)
        playbook.put(sweep)
        playbook.set(desk: .init(market: "MNQ", risk: 50), for: sweep.id)
        return playbook
    }

    func testTestsAddUpInR() {
        let p = book()
        for r in [1.0, -1, 3, 0] { p.log(r, for: sweep.id) }
        p.log(dollars: -25, for: sweep.id)
        let tally = Score(p.tests(of: sweep.id))
        XCTAssertEqual(tally.all, 5)
        XCTAssertEqual(tally.won, 2)
        XCTAssertEqual(tally.lost, 2)
        XCTAssertEqual(tally.net, "up 2.5R")
        XCTAssertEqual(tally.sum, "+2.5R")
        XCTAssertEqual(p.tests(of: sweep.id).map(\.short), ["−0.5R", "0R", "+3R", "−1R", "+1R"])
        XCTAssertTrue(p.fresh(UUID()).isEmpty)
    }

    /// One from the website without a risk turns the total into dollars, never a mix.
    func testDollarsWhenSomeRiskIsUnknown() {
        let tests = [TestTrade(result: 100, risk: 50), TestTrade(result: -180)]
        XCTAssertEqual(Score(tests).net, "down $80")
        XCTAssertEqual(Score(tests).sum, "−$80")
        XCTAssertEqual(tests[1].short, "−$180")
        XCTAssertEqual(Score([TestTrade]()).net, "even")
        XCTAssertEqual(Score([TestTrade(result: 0, risk: 50)]).sum, "0R")
    }

    func testRemovingAStrategyTakesItsTestsAndLeavesTheRest() {
        let p = book()
        let other = Strategy(name: "Gap")
        p.put(other)
        p.log(1, for: sweep.id)
        p.set(desk: .init(market: "ES", risk: 10), for: other.id)
        p.log(1, for: other.id)
        p.put(WriteUp(strategy: sweep.id, title: "1 test", body: "x"))
        p.remove(strategy: sweep.id)
        XCTAssertEqual(p.book.strategies.map(\.name), ["Gap"])
        XCTAssertEqual(p.book.tests.count, 1)
        XCTAssertTrue(p.book.writeUps.isEmpty)
    }

    func testACopyIsPrivateAndHasItsOwnName() {
        let p = book()
        var other = Strategy(name: "London sweep", words: [.risk: "one micro"])
        other.shared = true
        let copy = p.copy(other)
        XCTAssertEqual(copy.name, "London sweep 2")
        XCTAssertFalse(copy.shared)
        XCTAssertEqual(copy.copiedFrom, other.id)
        XCTAssertNotEqual(copy.id, other.id)
        XCTAssertEqual(copy.words, other.words)
    }

    func testAWriteUpCountsOnlyNewTests() {
        let p = book()
        p.log(1, for: sweep.id)
        p.log(1, for: sweep.id)
        p.put(WriteUp(strategy: sweep.id, title: "", body: "x", at: Clock.now.addingTimeInterval(1)))
        XCTAssertEqual(p.fresh(sweep.id).count, 2)
        p.change { $0.tests.append(TestTrade(strategy: self.sweep.id, at: Clock.now.addingTimeInterval(2), result: 1)) }
        XCTAssertEqual(p.fresh(sweep.id).count, 1)
    }

    func testItIsStillThereAfterClosingTheApp() {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/playbook.json")
        let p = Playbook(file: file)
        p.put(sweep)
        p.set(desk: .init(market: "MNQ", risk: 50), for: sweep.id)
        p.log(2, for: sweep.id)
        XCTAssertEqual(Playbook(file: file).book, p.book)
        p.erase()
        XCTAssertTrue(Playbook(file: file).book.strategies.isEmpty)
    }

    // MARK: The two sides

    func testSettling() {
        let base: Cells = ["a": .text("1"), "b": .text("1")]
        func with(_ a: String, _ b: String) -> Cells { ["a": .text(a), "b": .text(b)] }
        // Each side changed a different line, so both stay.
        XCTAssertEqual(Playbook.settle(base: base, mine: with("2", "1"), theirs: with("1", "3")), with("2", "3"))
        XCTAssertEqual(Playbook.settle(base: base, mine: with("2", "1"), theirs: with("3", "1")), with("2", "1"))
        XCTAssertNil(Playbook.settle(base: base, mine: nil, theirs: base))
        XCTAssertNil(Playbook.settle(base: base, mine: base, theirs: nil))
        // Written beats deleted.
        XCTAssertEqual(Playbook.settle(base: base, mine: nil, theirs: with("1", "3")), with("1", "3"))
        XCTAssertEqual(Playbook.settle(base: nil, mine: with("", "2"), theirs: with("5", "6")), with("5", "2"))
    }

    // MARK: In the check-in

    private func checkIn() -> CheckIn {
        var c = CheckIn(day: TradingDay())
        c.sleep = .sevenPlus
        c.mood = .calm
        c.push = .nothing
        c.answer(argument: .no)
        c.body = .fine
        return c
    }

    func testWaitingForAStrategy() {
        var c = checkIn()
        c.answer(own: .init(id: sweep.id, name: "London sweep"))
        XCTAssertEqual(c.nextStep, .room)
        XCTAssertTrue(c.plainText.hasSuffix("I’m waiting for London sweep."), c.plainText)
        XCTAssertEqual(c.waitingFor, "London sweep")
        XCTAssertEqual(c.plan.spoken, "I’m waiting for London sweep.")
        c.answer(setup: .sweep)
        XCTAssertNil(c.own)
        XCTAssertEqual(c.nextStep, .level)
    }

    /// What 595ca12 wrote on a real phone has none of the new fields.
    func testOldEntriesStillOpen() throws {
        var c = checkIn()
        c.answer(setup: .fourHourGap)
        let old = String(decoding: try JSONEncoder().encode(c), as: UTF8.self)
        XCTAssertFalse(old.contains("own"))
        XCTAssertEqual(try JSONDecoder().decode(CheckIn.self, from: Data(old.utf8)), c)
        let trade = String(decoding: try JSONEncoder().encode(Trade(result: 5)), as: UTF8.self)
        XCTAssertFalse(trade.contains("strategy"))
        XCTAssertEqual(try JSONDecoder().decode(Trade.self, from: Data(trade.utf8)).result, 5)
    }

    func testTheLastOneUsedComesFirst() {
        let p = book()
        p.put(Strategy(name: "Older", at: Clock.now.addingTimeInterval(-9000)))
        XCTAssertEqual(p.picks([]).map(\.name), ["London sweep", "Older"])
        var c = checkIn()
        c.answer(own: p.picks([])[1])
        c.signedAt = Clock.now.addingTimeInterval(60)
        XCTAssertEqual(p.picks([c]).map(\.name), ["Older", "London sweep"])
    }

    func testWordsFromTheWebsiteKeepTheirOwnSentences() {
        var s = sweep
        XCTAssertEqual(s.reading(.setup).map(\.spoken), ["I wait for a sweep of London low."])
        s.write("Price sweeps the low.\nAsia range is small", .setup)
        XCTAssertEqual(s.reading(.setup).map(\.spoken), ["I wait for: Price sweeps the low.", "Asia range is small."])
        s.write("  ", .setup)
        XCTAssertTrue(s.reading(.setup).isEmpty)
        XCTAssertEqual(s.written, [.entry])
    }

    func testAStrategyForOneMarketShowsThatMarket() {
        var strategy = Strategy(name: "Sweep")
        XCTAssertNil(strategy.onlyMarket(tradedOn: []))
        XCTAssertEqual(strategy.onlyMarket(tradedOn: ["MNQ", "NQ"]), "MNQ")
        XCTAssertNil(strategy.onlyMarket(tradedOn: ["MNQ", "MES"]))
        XCTAssertNil(strategy.onlyMarket(tradedOn: ["ZB", "MNQ"]))

        strategy.write("MGC only, never at lunch", .market)
        XCTAssertEqual(strategy.onlyMarket(tradedOn: ["MNQ"]), "MGC")
        strategy.write("NQ, ES", .market)
        XCTAssertNil(strategy.onlyMarket(tradedOn: ["NQ"]))
    }

    func testThePictureIsMade() throws {
        let url = try XCTUnwrap(StrategyPicture.file(sweep))
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path))
        XCTAssertEqual(image.size.width * image.scale, 1080)
        XCTAssertGreaterThanOrEqual(image.size.height * image.scale, 1350)
        XCTAssertEqual(url.lastPathComponent, "London sweep.png")
        // The name is there, in ink, above the first line of the strategy.
        let top = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(x: 78, y: 84, width: 924, height: 200)))
        var dots = [UInt8](repeating: 0, count: 924 * 200 * 4)
        let paper = try XCTUnwrap(
            CGContext(
                data: &dots,
                width: 924,
                height: 200,
                bitsPerComponent: 8,
                bytesPerRow: 924 * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        paper.draw(top, in: CGRect(x: 0, y: 0, width: 924, height: 200))
        XCTAssertGreaterThan(stride(from: 1, to: dots.count, by: 4).filter { dots[$0] < 100 }.count, 5_000)
    }
}

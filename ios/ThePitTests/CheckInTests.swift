import SwiftUI
import XCTest

@testable import ThePit

@MainActor final class CheckInTests: XCTestCase {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/check-ins.json")

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    private func full() -> CheckIn {
        var c = CheckIn(day: TradingDay(date("2027-01-01T13:53:00Z")))
        c.sleep = .fiveToSix
        c.mood = .tired
        c.push = .loss
        c.keptGoingAfterLoss = true
        c.answer(argument: .madeRight)
        c.body = .fine
        c.answer(account: Account(name: "Topstep 50K", room: 700))
        c.stop = .init(loss: 300, trades: 2)
        c.answer(setup: .sweep)
        c.level = .asiaHigh
        c.promise = .walkAway
        return c
    }

    func testTradingDayTurnsOverAtSixInNewYork() {
        XCTAssertEqual(TradingDay(date("2027-01-05T22:59:00Z")).name, "Tuesday")
        XCTAssertEqual(TradingDay(date("2027-01-05T23:00:00Z")).name, "Wednesday")
        XCTAssertEqual(TradingDay(date("2027-01-08T23:30:00Z")).name, "Monday")
        XCTAssertEqual(TradingDay(date("2027-01-10T17:00:00Z")), TradingDay(date("2027-01-11T15:00:00Z")))
    }

    func testDayBefore() {
        let friday = TradingDay(date("2027-01-08T15:00:00Z"))
        XCTAssertTrue(TradingDay(date("2027-01-07T15:00:00Z")).isDayBefore(friday))
        XCTAssertFalse(friday.isDayBefore(TradingDay(date("2027-01-11T15:00:00Z"))))
    }

    func testWholeSentence() {
        XCTAssertEqual(
            full().plainText,
            "I slept 5 to 6 hours. I’m tired. I want to make back a loss. I argued with someone and made it right. I’m sober and well. I’m waiting for a sweep of Asia high, then a 5-minute entry. Topstep 50K has $700 left. I stop at $300 or 2 trades. If I lose two in a row, I walk away for 15 minutes."
        )
        XCTAssertNil(full().nextStep)
    }

    func testNotTradingSkipsTheMoney() {
        var c = full()
        c.account = nil
        c.stop = nil
        c.promise = nil
        c.answer(setup: .none)
        XCTAssertNil(c.nextStep)
        XCTAssertTrue(c.plainText.hasSuffix("I’m sober and well. I’m not trading today."))
    }

    func testNotSoberOrWellIsAnsweredBack() {
        for body in [CheckIn.Body.drinking, .high, .sick] {
            var c = full()
            c.answer(body: body)
            XCTAssertEqual(c.nextStep, .body)
            c.keptGoingAfterBody = true
            XCTAssertNil(c.nextStep)
        }
        var c = CheckIn(day: TradingDay(), sleep: .under5, mood: .tired, push: .nothing, argument: .no)
        c.answer(body: .sick)
        c.sitOut()
        XCTAssertNil(c.nextStep)
        XCTAssertTrue(c.plainText.hasSuffix("I’m sick. I’m not trading today."))
    }

    func testOneTradeADaySkipsThePromise() {
        var c = full()
        c.promise = nil
        XCTAssertEqual(c.nextStep, .promise)
        c.stop = .init(loss: 300, trades: 1)
        XCTAssertNil(c.nextStep)
    }

    func testADayOffDoesNotReplaceTheLastPlan() {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        let store = CheckInStore(file: file, defaults: defaults)
        let plan = full()
        store.sign(plan)
        var off = CheckIn(day: TradingDay(date("2027-01-04T15:00:00Z")))
        off.answer(setup: .none)
        store.sign(off)
        XCTAssertEqual(store.previousPlan(to: TradingDay(date("2027-01-05T15:00:00Z"))), plan)
    }

    func testSetupWithoutALevel() {
        var c = full()
        c.answer(setup: .fourHourGap)
        XCTAssertNil(c.nextStep)
        XCTAssertTrue(c.plainText.contains("I’m waiting for a 4-hour gap, then a 5-minute entry."))
        c.answer(setup: .failedBreakout)
        XCTAssertEqual(c.nextStep, .level)
    }

    func testUnsettledArgumentIsAskedUntilTheyKeepGoing() {
        var c = full()
        c.answer(argument: .notRight)
        XCTAssertEqual(c.nextStep, .argument)
        c.keptGoing = true
        XCTAssertNil(c.nextStep)
    }

    func testWantingToMakeBackALossIsAnsweredBack() {
        var c = full()
        c.answer(push: .loss)
        XCTAssertEqual(c.nextStep, .push)
        XCTAssertTrue(c.plainText.contains("I want to make back a loss."))
        c.keptGoingAfterLoss = true
        XCTAssertNil(c.nextStep)
        c.answer(push: .bored)
        XCTAssertNil(c.nextStep)
    }

    func testParagraphsNeverChangeTheWords() {
        let c = full()
        let three = c.sentence(paragraphs: true)
        XCTAssertEqual(three.spoken, c.plainText)
        XCTAssertEqual(three.filter(\.startsParagraph).map(\.text), ["I’m waiting for", "Topstep 50K has"])
    }

    func testLessRoomAsksForTheStopAgain() {
        var c = full()
        c.answer(account: Account(name: "Apex", room: 200))
        XCTAssertEqual(c.nextStep, .stop)
    }

    func testStoreDropsAnOldDraftAndKeepsTheLastSigned() {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        var c = full()
        CheckInStore(file: file, defaults: defaults).keep(c)
        XCTAssertEqual(CheckInStore(file: file, defaults: defaults).today(c.day), c)
        c.signedAt = date("2027-01-01T13:53:00Z")
        CheckInStore(file: file, defaults: defaults).sign(c)
        let later = TradingDay(date("2027-01-04T15:00:00Z"))
        let store = CheckInStore(file: file, defaults: defaults)
        XCTAssertNil(store.today(later).sleep)
        XCTAssertEqual(store.previous(to: later), c)
        XCTAssertEqual(store.accounts.first?.room, 700)
        let next = CheckIn(day: later, sleep: .under5, signedAt: .now)
        store.sign(next)
        XCTAssertEqual(CheckInStore(file: file, defaults: defaults).signed, [c, next])
    }

    func testHabitIsAskedOnlyWhenChosen() {
        var c = full()
        XCTAssertFalse(c.steps.contains(.habit))
        c.habit = .gym
        XCTAssertEqual(c.nextStep, .habit)
        c.habitAnswer = .later
        XCTAssertNil(c.nextStep)
        XCTAssertTrue(c.plainText.contains("I’m going to the gym after I trade."))
    }

    func testChangingTheHabitKeepsTheRestOfTheDraft() {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        let store = CheckInStore(file: file, defaults: defaults)
        let c = full()
        store.keep(c)
        store.habit = .walk
        XCTAssertEqual(store.today(c.day).nextStep, .habit)
        XCTAssertEqual(store.today(c.day).promise, c.promise)
        store.habit = nil
        XCTAssertEqual(store.today(c.day), c)
    }

    func testUnreadableCheckInsAreSetAside() throws {
        let folder = file.deletingLastPathComponent()
        let odd = Data("not a check-in".utf8)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try odd.write(to: file)
        CheckInStore(file: file, defaults: UserDefaults(suiteName: "tests")!).keep(full())

        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let copy = try XCTUnwrap(names.first { $0.hasPrefix("check-ins.unread") })
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: copy)), odd)
    }

    func testSentenceFitsAndFontsAreInstalled() {
        for name in [PitFont.regular, PitFont.medium, PitFont.bold] {
            XCTAssertNotNil(UIFont(name: name, size: 20), name)
        }
        var c = full()
        c.push = .missingOut
        c.body = .drinking
        c.keptGoingAfterBody = true
        c.answer(setup: .failedBreakout)
        c.level = .newYorkHigh
        let area = CGSize(width: 331, height: 500)
        let layout = SentenceLayout(c.sentence(paragraphs: true), in: area, largest: 42)
        XCTAssertLessThanOrEqual(layout.height, area.height)
        XCTAssertTrue(layout.words.allSatisfy { $0.x + $0.width <= area.width + 0.5 })
        let large = SentenceLayout(c.sentence(), in: CGSize(width: 331, height: 200), largest: 42, floor: 36)
        XCTAssertEqual(large.size, 36)
    }

    /// The moving words are pictures. They have to stand exactly where the page's own words do, or they jump when they
    /// land.
    func testMovingWordsLookLikeThePage() throws {
        func box(_ image: UIImage) -> [Int] {
            let picture = image.cgImage!
            let w = picture.width
            let h = picture.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            let page = CGContext(
                data: &bytes,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            page.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            var box = [w, h, 0, 0]
            for y in 0..<h {
                for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 100 {
                    box = [min(box[0], x), min(box[1], y), max(box[2], x), max(box[3], y)]
                }
            }
            return box
        }
        for size in SentenceLayout.steps {
            for (text, bold) in [("slept", false), ("hours.", true), ("I’m", false)] {
                let spare = (size * 0.3).rounded(.up)
                let word = Ink.draw(
                    text,
                    bold: bold,
                    size: size,
                    color: UIColor.black.cgColor,
                    at: .zero,
                    spare: spare,
                    scale: 3
                )
                let renderer = ImageRenderer(
                    content: Text(verbatim: text).font(.custom(bold ? PitFont.bold : PitFont.regular, fixedSize: size))
                        .tracking(size * SentenceLayout.tracking)
                        .fixedSize().foregroundStyle(.black).frame(
                            width: word.size.width - spare,
                            height: word.size.height - spare,
                            alignment: .topLeading
                        ).padding([.top, .leading], spare)
                )
                renderer.scale = 3
                let mine = box(word)
                let page = box(try XCTUnwrap(renderer.uiImage))
                print("INK \(size) \(text) \(mine) \(page)")
                XCTAssertTrue(zip(mine, page).allSatisfy { abs($0 - $1) <= 2 }, "\(size) \(text) \(mine) \(page)")
            }
        }
    }
}

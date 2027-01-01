import XCTest
@testable import ThePit

final class CheckInTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    private func full() -> CheckIn {
        var c = CheckIn(day: TradingDay(date("2027-01-01T13:53:00Z")))
        c.sleep = .fiveToSix; c.mood = .tired; c.push = .loss; c.keptGoingAfterLoss = true
        c.answer(argument: .madeRight); c.body = .fine
        c.answer(account: Account(name: "Topstep 50K", room: 700))
        c.stop = .init(loss: 300, trades: 2)
        c.answer(setup: .sweep); c.level = .asiaHigh; c.promise = .walkAway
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
        XCTAssertEqual(full().plainText, "I slept 5 to 6 hours. I’m tired. I want to make back a loss. I argued with someone and made it right. I’m sober and well. I’m waiting for a sweep of Asia high, then a 5-minute entry. Topstep 50K has $700 left. I stop at $300 or 2 trades. If I lose two in a row, I walk away for 15 minutes.")
        XCTAssertNil(full().nextStep)
    }

    func testNotTradingSkipsTheMoney() {
        var c = full()
        c.account = nil; c.stop = nil; c.promise = nil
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
        let store = Store(defaults: defaults), plan = full()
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
        let c = full(), three = c.sentence(paragraphs: true)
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
        Store(defaults: defaults).keep(c)
        XCTAssertEqual(Store(defaults: defaults).today(c.day), c)
        c.signedAt = date("2027-01-01T13:53:00Z")
        Store(defaults: defaults).sign(c)
        let later = TradingDay(date("2027-01-04T15:00:00Z"))
        let store = Store(defaults: defaults)
        XCTAssertNil(store.today(later).sleep)
        XCTAssertEqual(store.previous(to: later), c)
        XCTAssertEqual(store.accounts.first?.room, 700)
        let next = CheckIn(day: later, sleep: .under5, signedAt: .now)
        store.sign(next)
        XCTAssertEqual(Store(defaults: defaults).signed, [c, next])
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
        let store = Store(defaults: defaults), c = full()
        store.keep(c)
        store.habit = .walk
        XCTAssertEqual(store.today(c.day).nextStep, .habit)
        XCTAssertEqual(store.today(c.day).promise, c.promise)
        store.habit = nil
        XCTAssertEqual(store.today(c.day), c)
    }

    func testUnreadableDataIsSetAside() {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        let odd = Data("not a check-in".utf8)
        defaults.set(odd, forKey: "check-in")
        Store(defaults: defaults).keep(full())
        XCTAssertTrue(defaults.dictionaryRepresentation().contains { $0.key.hasPrefix("check-in-unread") && $0.value as? Data == odd })
    }

    func testSentenceFitsAndFontsAreInstalled() {
        for name in [PitFont.regular, PitFont.medium, PitFont.bold] { XCTAssertNotNil(UIFont(name: name, size: 20), name) }
        var c = full()
        c.push = .missingOut; c.body = .drinking; c.keptGoingAfterBody = true
        c.answer(setup: .failedBreakout); c.level = .newYorkHigh
        let area = CGSize(width: 331, height: 500)
        let layout = SentenceLayout(c.sentence(paragraphs: true), in: area, largest: 42)
        XCTAssertLessThanOrEqual(layout.height, area.height)
        XCTAssertTrue(layout.words.allSatisfy { $0.x + $0.width <= area.width + 0.5 })
        let large = SentenceLayout(c.sentence(), in: CGSize(width: 331, height: 200), largest: 42, floor: 36)
        XCTAssertEqual(large.size, 36)
    }
}

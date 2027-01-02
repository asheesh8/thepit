import XCTest

@testable import ThePit

/// Plays the days in `shared/example-days.json`. Android plays the same file, so both apps stop at the same moment.
@MainActor final class ExampleDaysTests: XCTestCase {
    private struct File: Decodable { var days: [Day] }

    private struct Day: Decodable {
        var name: String
        var accounts: [ExampleAccount]
        var morning: Morning?
        var then: Answer?
        var steps: [Step]
    }

    private struct ExampleAccount: Decodable {
        var name: String?
        var rule: LimitRule
        var balance: Int?
        var highest: Int?
        var lock: Int?
        var dailyLoss: Int?
        var typedRoom: Int?
    }

    private struct Morning: Decodable {
        var loss: Int?
        var trades: Int?
        var promise: CheckIn.Promise?
        var noTrade: Bool?
    }

    private struct Step: Decodable {
        var trade: Int?
        var want: Trade.Want?
        var on: String?
        /// What the trader types as the account's balance.
        var balance: Int?
        var action: Action?
        var then: Answer?

        enum CodingKeys: String, CodingKey {
            case trade, want, on, balance, then
            case action = "do"
        }
    }

    private enum Action: String, Decodable {
        case finishWalk = "finish the walk"
        case undoTrade = "undo the last trade"
        case stop = "stop for today"
        case close = "close the day"
        case nextDay = "start the next day"
    }

    private struct Answer: Decodable {
        var page: String?
        var left: Int?
        var tradesLeft: Int?
        var nearest: String?
        var limit: Int?
        var room: Int?
    }

    /// January 4, 2027, at 10:00 AM in New York. A Monday.
    private static let morning = Date(timeIntervalSince1970: 1_799_074_800)

    private static var file: URL {
        let tests = URL(filePath: #filePath).deletingLastPathComponent()
        return tests.appending(path: "../../shared/example-days.json").standardized
    }

    func testEveryExampleDay() async throws {
        let days = try JSONDecoder().decode(File.self, from: Data(contentsOf: Self.file)).days
        XCTAssertFalse(days.isEmpty)
        for day in days { play(day) }
    }

    private func play(_ day: Day) {
        let ledger = Ledger(file: nil)
        ledger.change { $0.accounts = day.accounts.map(Self.account) }
        var now = Self.morning
        var checkIn = Self.checkIn(day.morning, at: now)

        if let answer = day.then { check(answer, ledger, checkIn, now, "\(day.name), in the morning") }
        for (index, step) in day.steps.enumerated() {
            now.addTimeInterval(60)
            if step.action == .nextDay {
                now.addTimeInterval(24 * 3600)
                checkIn = Self.checkIn(nil, at: now)
            }
            take(step, ledger, checkIn, now)
            if let answer = step.then { check(answer, ledger, checkIn, now, "\(day.name), step \(index + 1)") }
        }
    }

    private func take(_ step: Step, _ ledger: Ledger, _ checkIn: CheckIn, _ now: Date) {
        let today = TradingDay(now)
        if let result = step.trade {
            let account = ledger.account(named: step.on ?? "A")
            let trade = Trade(at: now, day: today, result: result, account: account?.id, want: step.want)
            ledger.add(trade, promise: checkIn.promise, now: now)
        }
        if let balance = step.balance, let account = ledger.account(named: "A") {
            ledger.update(account.id) { $0.type(balance: balance, closed: false, counts: true, now: now) }
        }
        switch step.action {
        case .finishWalk: ledger.change { $0.hold = nil }
        case .undoTrade: ledger.remove(ledger.book.trades.last!)
        case .stop: ledger.stopForToday(today)
        case .close: ledger.close(Closing(day: today, traded: true, kept: .kept, count: ledger.trades(on: today).count))
        case .nextDay: ledger.open(today)
        case nil: break
        }
    }

    private func check(_ answer: Answer, _ ledger: Ledger, _ checkIn: CheckIn, _ now: Date, _ moment: String) {
        let today = TradingDay(now)
        let state = DayState(checkIn: checkIn, book: ledger.book, day: today)
        let account = ledger.account(named: "A")
        if let page = answer.page { XCTAssertEqual(Self.name(of: state.page), page, moment) }
        if let left = answer.left { XCTAssertEqual(state.left, left, "left: \(moment)") }
        if let tradesLeft = answer.tradesLeft { XCTAssertEqual(state.tradesLeft, tradesLeft, "trades left: \(moment)") }
        if let nearest = answer.nearest { XCTAssertEqual("\(state.nearest)", nearest, moment) }
        if let limit = answer.limit { XCTAssertEqual(account?.limit, limit, "limit: \(moment)") }
        if let room = answer.room { XCTAssertEqual(account?.room(on: today), room, "room: \(moment)") }
    }

    private static func name(of page: DayState.Page) -> String {
        switch page {
        case .notCheckedIn: "not checked in"
        case .notTrading: "not trading"
        case .hold: "hold"
        case .open: "open"
        case .stopped(let why): "stopped: \(why)"
        case .closed: "closed"
        }
    }

    private static func account(_ example: ExampleAccount) -> PropAccount {
        let name = example.name ?? "A"
        if let room = example.typedRoom { return PropAccount(name: name, told: room, now: morning) }
        return PropAccount(
            name: name,
            start: 50_000,
            maxLoss: 2_000,
            rule: example.rule,
            lock: example.lock,
            dailyLoss: example.dailyLoss,
            balance: example.balance,
            highest: example.highest,
            now: morning
        )
    }

    /// Without a morning, the check-in was never signed.
    private static func checkIn(_ morning: Morning?, at now: Date) -> CheckIn {
        var checkIn = CheckIn(day: TradingDay(now))
        guard let morning else { return checkIn }
        checkIn.signedAt = now
        checkIn.promise = morning.promise
        if morning.noTrade == true {
            checkIn.setup = CheckIn.Setup.none
            return checkIn
        }
        checkIn.setup = .fourHourGap
        checkIn.account = Account(name: "A", room: 700)
        if let loss = morning.loss, let trades = morning.trades {
            checkIn.stop = CheckIn.Stop(loss: loss, trades: trades)
        }
        return checkIn
    }
}

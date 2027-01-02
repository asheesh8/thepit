import Foundation
import Testing

@testable import ThePit

/// What earns a badge. No server needed.
struct BadgeTests {
    /// Trading days in a row, oldest first.
    private func tradingDays(_ count: Int) -> [TradingDay] {
        var day = TradingDay(Date(timeIntervalSince1970: 1_767_000_000))
        var days: [TradingDay] = []
        for _ in 0..<count {
            days.insert(day, at: 0)
            day = day.previous
        }
        return days
    }

    private func closing(_ day: TradingDay, _ kept: Closing.Kept = .kept) -> Closing {
        Closing(day: day, traded: true, kept: kept, signedAt: day.middle)
    }

    private func badge(_ kind: Badge.Kind, in book: Ledger.Book) throws -> Badge {
        try #require(Badge.all(in: book).first { $0.kind == kind })
    }

    @Test func aNewTraderHasNoneYet() {
        let all = Badge.all(in: Ledger.Book())
        #expect(all.count == 11)
        #expect(all.allSatisfy { !$0.isEarned && $0.count == 0 && $0.progress == 0 })
    }

    @Test func theNextOneIsTheClosest() {
        var book = Ledger.Book()
        #expect(Badge.all(in: book).next?.kind == .closed1, "Before any has begun, the easiest one")
        book.closings = tradingDays(4).map { closing($0) }
        #expect(Badge.all(in: book).next?.kind == .keptLimits5InARow)
    }

    @Test func onlyTheHighestOfEachIsShown() {
        var book = Ledger.Book()
        book.closings = tradingDays(20).map { closing($0) }
        let shown = Set(Badge.all(in: book).highestEarned.map(\.kind))
        #expect(shown == [.closed20, .keptLimits20InARow], "Not 1 day closed, and not 5 in a row")
    }

    @Test func aBadDayStartsTheRunAgain() throws {
        let days = tradingDays(9)
        var book = Ledger.Book()
        book.closings = days.enumerated().map { closing($1, $0 == 3 ? .pastLoss : .kept) }
        #expect(try badge(.keptLimits5InARow, in: book).earnedOn == days[8])
        #expect(try badge(.keptLimits20InARow, in: book).count == 5)
        #expect(try badge(.keptLimits50, in: book).count == 8, "Not in a row, so the other eight all count")
        #expect(try badge(.closed1, in: book).earnedOn == days[0])
    }

    @Test func aBadDayLaterDoesNotTakeABadgeAway() throws {
        let days = tradingDays(9)
        var book = Ledger.Book()
        book.closings = days.enumerated().map { closing($1, $0 == 6 ? .sizedUp : .kept) }
        #expect(try badge(.keptLimits5InARow, in: book).earnedOn == days[4])
    }

    /// The log decides, not the answer.
    @Test func sayingTheLimitsWereKeptIsNotEnough() throws {
        var book = Ledger.Book()
        book.closings = tradingDays(5).map { day in
            var closing = self.closing(day)
            closing.logged = .pastLoss
            return closing
        }
        #expect(try badge(.keptLimits5InARow, in: book).count == 0)
    }

    @Test func walkingAwayTakesFifteenMinutes() throws {
        let days = tradingDays(4)
        var book = Ledger.Book()
        func addTrade(on day: TradingDay, minute: Double, result: Int) {
            let time = day.middle.addingTimeInterval(minute * 60)
            book.trades.append(Trade(at: time, day: day, result: result, market: "MNQ"))
        }
        book.closings = days.map { closing($0) }
        for day in days {
            addTrade(on: day, minute: 0, result: -50)
            addTrade(on: day, minute: 5, result: -50)
        }
        // Days 0 and 3 end after the second loss. Day 1 goes on after 15 minutes, and day 2 after 14.
        addTrade(on: days[1], minute: 20, result: 80)
        addTrade(on: days[2], minute: 19, result: 80)
        #expect(try badge(.walkedAway3, in: book).earnedOn == days[3])

        book.trades.removeAll { $0.day == days[3] }
        #expect(try badge(.walkedAway3, in: book).count == 2)
    }

    @Test func theOthersCountWhatTheyNameOnly() throws {
        let days = tradingDays(20)
        var book = Ledger.Book()
        for (index, day) in days.enumerated() {
            var closing = self.closing(day)
            closing.goal = index < 10 ? .did : .mostly
            closing.note = "wait"
            // Every fifth day without a trade. On the first of them the setup did come.
            if index % 5 == 0 {
                closing.traded = false
                closing.kept = nil
                closing.waited = index == 0 ? .came : .never
            }
            book.closings.append(closing)
            book.trades.append(Trade(at: day.middle, day: day, result: 10, market: "MNQ", inPlan: index != 0))
        }
        #expect(try badge(.didWhatISaid10, in: book).earnedOn == days[9])
        #expect(try badge(.satOut3, in: book).earnedOn == days[15])
        #expect(try badge(.wroteNotes50, in: book).count == 20)
        #expect(try badge(.inPlan20InARow, in: book).count == 19)
        #expect(try badge(.closed20, in: book).earnedOn == days[19])
    }
}

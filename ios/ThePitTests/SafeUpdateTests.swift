import XCTest

@testable import ThePit

/// Two ways back: a copy of the journal from before an update, and an account removed by mistake.
@MainActor final class SafeUpdateTests: XCTestCase {
    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "ledger.json") }
    private func copy(before build: String) -> URL { folder.appending(path: "ledger.before-\(build).json") }

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func ledgerWithAnAccount() -> (Ledger, PropAccount) {
        let ledger = Ledger(file: file, build: "3")
        let account = PropAccount(name: "Apex 50K", told: 1_250)
        ledger.change { $0.accounts = [account] }
        return (ledger, account)
    }

    func testAnUpdateKeepsTheJournalAsItFoundIt() async throws {
        _ = ledgerWithAnAccount()
        let old = try Data(contentsOf: file)

        let updated = Ledger(file: file, build: "4")
        updated.change { $0.accounts = [] }
        XCTAssertEqual(try Data(contentsOf: copy(before: "4")), old)

        // Opening the same build again must not write over the copy.
        _ = Ledger(file: file, build: "4")
        XCTAssertEqual(try Data(contentsOf: copy(before: "4")), old)
    }

    func testDeletingEverythingDeletesTheCopiesToo() async {
        _ = ledgerWithAnAccount()
        let updated = Ledger(file: file, build: "4")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy(before: "4").path))
        updated.erase()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy(before: "4").path))
    }

    func testARemovedAccountComesBackWithItsTradesAndDollars() async {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.add(Trade(result: -50, account: account.id), promise: nil)
        ledger.remove(account: account.id)
        XCTAssertTrue(ledger.book.accounts.isEmpty)
        XCTAssertEqual(ledger.book.trades.count, 1)

        // Also after closing the app.
        let reopened = Ledger(file: file, build: "3")
        reopened.open()
        reopened.bringBackAccount()
        XCTAssertEqual(reopened.book.accounts.map(\.id), [account.id])
        XCTAssertEqual(reopened.book.accounts.first?.room(on: TradingDay()), 1_200)
        XCTAssertNil(reopened.returnableAccount)
    }

    func testARemovedAccountIsForgottenNextSession() async {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.remove(account: account.id)
        ledger.open(TradingDay(Date.now.addingTimeInterval(4 * 24 * 3600)))
        XCTAssertNil(ledger.book.removedAccount)
    }

    func testAnAccountWithTheSameNameIsNotDoubled() async {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.remove(account: account.id)
        ledger.change { $0.accounts = [PropAccount(name: "Apex 50K", told: 900)] }
        ledger.bringBackAccount()
        XCTAssertEqual(ledger.book.accounts.count, 1)
    }

    // MARK: Trades whose account is gone

    private let morning = Date(timeIntervalSince1970: 1_798_815_600)

    private func twoAccounts() -> (Ledger, old: PropAccount, new: PropAccount) {
        let ledger = Ledger(file: file, build: "3")
        let old = PropAccount(name: "Old", start: 50_000, maxLoss: 2_000, rule: .fixed, now: morning)
        let new = PropAccount(name: "New", start: 50_000, maxLoss: 2_000, rule: .highestClose, now: morning)
        ledger.change { $0.accounts = [old, new] }
        return (ledger, old, new)
    }

    private func trade(_ result: Int, minutes: Double, on account: UUID?) -> Trade {
        let at = morning.addingTimeInterval(minutes * 60)
        return Trade(at: at, day: TradingDay(at), result: result, account: account)
    }

    func testMovingATradeMovesItsDollars() async {
        let (ledger, old, new) = twoAccounts()
        let loss = trade(-100, minutes: 10, on: old.id)
        ledger.add(loss, promise: nil, now: loss.at)
        ledger.move([loss], to: new.id)
        XCTAssertEqual(ledger.book.accounts.map(\.balance), [50_000, 49_900])
        XCTAssertEqual(ledger.book.trades.map(\.account), [new.id])

        ledger.move([loss], to: new.id)
        XCTAssertEqual(ledger.book.accounts.map(\.balance), [50_000, 49_900], "It was there already")
        ledger.move([loss], to: nil)
        XCTAssertEqual(ledger.book.accounts.map(\.balance), [50_000, 50_000])
    }

    func testABalanceTypedAfterTheTradeAlreadyHasIt() async {
        let (ledger, old, _) = twoAccounts()
        let loss = trade(-100, minutes: 10, on: old.id)
        ledger.add(loss, promise: nil, now: loss.at)
        ledger.remove(account: old.id)
        let hourLater = morning.addingTimeInterval(3_600)
        let later = PropAccount(name: "Later", start: 150_000, maxLoss: 4_500, rule: .fixed, now: hourLater)
        ledger.change { $0.accounts.append(later) }

        XCTAssertEqual(ledger.book.tradesWithoutTheirAccount.map(\.id), [loss.id])
        ledger.move(ledger.book.tradesWithoutTheirAccount, to: later.id)
        XCTAssertEqual(ledger.account(later.id)?.balance, 150_000)
        XCTAssertTrue(ledger.book.tradesWithoutTheirAccount.isEmpty)
    }

    func testATradeOnNoAccountIsLeftAlone() async {
        let (ledger, _, _) = twoAccounts()
        let loss = trade(-100, minutes: 10, on: nil)
        ledger.add(loss, promise: nil, now: loss.at)
        XCTAssertTrue(ledger.book.tradesWithoutTheirAccount.isEmpty)
    }

    func testAnEarlierWinRaisesALimitThatFollowsTheClose() async {
        let (ledger, old, new) = twoAccounts()
        let win = trade(500, minutes: 10, on: old.id)
        ledger.add(win, promise: nil, now: win.at)
        ledger.open(TradingDay(morning.addingTimeInterval(4 * 24 * 3_600)))
        ledger.move([win], to: new.id)
        XCTAssertEqual(ledger.account(new.id)?.limit, 48_500)
    }
}
